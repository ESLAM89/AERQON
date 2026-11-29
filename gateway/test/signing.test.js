import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';

import { cadesBes } from '../src/cades.js';
import { certIssuerAndSerial, oid, pemToDer, setOf } from '../src/der.js';
import { etaHash, etaSerialize } from '../src/eta-serialize.js';
import { pemSigner } from '../src/signers.js';
import { hasOpenssl, makeCert } from './helpers.js';

const fixture = JSON.parse(readFileSync(new URL('./fixtures/eta_document.json', import.meta.url), 'utf8'));

test('serialization matches the AERQON app (Dart) byte for byte', () => {
  assert.equal(etaSerialize(fixture.document), fixture.serialized);
  assert.equal(etaHash(fixture.document), fixture.hash);
});

test('ETA serialization rules', () => {
  assert.equal(etaSerialize({ a: 1 }), '"A""1"');
  assert.equal(etaSerialize({ x: { y: 'z' }, l: [{ k: 1 }, { k: 2 }] }), '"X""Y""z""L""L""K""1""L""K""2"');
  assert.equal(etaSerialize({ a: 'b', signatures: [{ value: 'x' }] }), '"A""b"');
  assert.equal(etaSerialize({ refs: ['u1', 'u2'] }), '"REFS""REFS""u1""REFS""u2"');
});

test('DER helpers', () => {
  assert.equal(oid('1.2.840.113549.1.7.2').toString('hex'), '06092a864886f70d010702');
  const s = setOf([Buffer.from([0x04, 0x01, 0x02]), Buffer.from([0x02, 0x01, 0x01])]);
  assert.equal(s.toString('hex'), '3106020101040102'); // sorted
});

for (const kind of ['rsa', 'ec']) {
  test(`CAdES-BES (${kind}) verifies with OpenSSL and carries the ETA signed attributes`, { skip: !hasOpenssl }, async () => {
    const c = makeCert(kind);
    const signer = pemSigner({ keyFile: c.keyFile, certFile: c.certFile });
    const content = Buffer.from(fixture.serialized, 'utf8');
    const sig = Buffer.from(await cadesBes(content, signer), 'base64');
    writeFileSync(join(c.dir, 'sig.der'), sig);
    writeFileSync(join(c.dir, 'data.txt'), content);
    // throws if the signature, message digest or certificate do not check out
    execFileSync('openssl', ['cms', '-verify', '-inform', 'DER', '-in', join(c.dir, 'sig.der'), '-binary', '-content', join(c.dir, 'data.txt'), '-CAfile', c.certFile, '-purpose', 'any', '-out', '/dev/null'], { stdio: 'pipe' });
    const dump = execFileSync('openssl', ['cms', '-cmsout', '-print', '-inform', 'DER', '-in', join(c.dir, 'sig.der')]).toString();
    for (const a of ['contentType', 'signingTime', 'messageDigest', 'signingCertificateV2']) assert.match(dump, new RegExp(a));
    assert.doesNotMatch(dump, /eContent: <ABSENT>[\s\S]*eContent: [0-9A-F]/); // detached
    // tampered content must fail
    writeFileSync(join(c.dir, 'data.txt'), Buffer.concat([content, Buffer.from(' ')]));
    assert.throws(() => execFileSync('openssl', ['cms', '-verify', '-inform', 'DER', '-in', join(c.dir, 'sig.der'), '-binary', '-content', join(c.dir, 'data.txt'), '-CAfile', c.certFile, '-purpose', 'any', '-out', '/dev/null'], { stdio: 'pipe' }));
  });
}

test('certificate issuer / serial extraction', { skip: !hasOpenssl }, () => {
  const c = makeCert();
  const { issuerTlv, serialTlv } = certIssuerAndSerial(pemToDer(c.certPem));
  assert.equal(issuerTlv[0], 0x30);
  assert.equal(serialTlv[0], 0x02);
});
