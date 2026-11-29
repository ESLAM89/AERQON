// Real PKCS#11 signing against SoftHSM (skipped when SoftHSM or pkcs11js is not installed).
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';

import { cadesBes } from '../src/cades.js';
import { pkcs11Signer } from '../src/signers.js';
import { hasOpenssl } from './helpers.js';

const LIB = ['/usr/lib/softhsm/libsofthsm2.so', '/usr/local/lib/softhsm/libsofthsm2.so', '/opt/homebrew/lib/softhsm/libsofthsm2.so'].find(existsSync);
let pkcs11 = true;
try {
  await import('pkcs11js');
} catch {
  pkcs11 = false;
}
const tool = (bin) => {
  try {
    execFileSync('which', [bin], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
};
const ready = LIB && pkcs11 && hasOpenssl && tool('softhsm2-util') && tool('pkcs11-tool');

test('signs with a PKCS#11 token (SoftHSM) and the signature verifies', { skip: !ready && 'SoftHSM / pkcs11js / opensc not installed' }, async () => {
  const dir = mkdtempSync(join(tmpdir(), 'hsm-'));
  mkdirSync(join(dir, 'tokens'));
  writeFileSync(join(dir, 'conf'), `directories.tokendir = ${join(dir, 'tokens')}\n`);
  process.env.SOFTHSM2_CONF = join(dir, 'conf');
  const run = (bin, args) => execFileSync(bin, args, { stdio: 'pipe', env: process.env });
  run('softhsm2-util', ['--init-token', '--free', '--label', 'ETA', '--pin', '1234', '--so-pin', '5678']);
  run('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', join(dir, 'k.pem'), '-out', join(dir, 'c.pem'), '-days', '5', '-subj', '/CN=Token Seal']);
  run('openssl', ['pkcs8', '-topk8', '-nocrypt', '-in', join(dir, 'k.pem'), '-out', join(dir, 'k8.pem')]);
  run('openssl', ['x509', '-in', join(dir, 'c.pem'), '-outform', 'DER', '-out', join(dir, 'c.der')]);
  run('softhsm2-util', ['--import', join(dir, 'k8.pem'), '--token', 'ETA', '--label', 'seal', '--id', '01', '--pin', '1234']);
  run('pkcs11-tool', ['--module', LIB, '--token-label', 'ETA', '--login', '--pin', '1234', '--write-object', join(dir, 'c.der'), '--type', 'cert', '--id', '01', '--label', 'Token Seal']);

  await assert.rejects(pkcs11Signer({ library: LIB, pin: '0000' }), /الرقم السري/);
  const s = await pkcs11Signer({ library: LIB, pin: '1234' });
  assert.match(s.info().subject, /Token Seal/);
  const data = Buffer.from('"ISSUER""ID""123456789"', 'utf8');
  writeFileSync(join(dir, 'sig.der'), Buffer.from(await cadesBes(data, s), 'base64'));
  s.close();
  writeFileSync(join(dir, 'd.txt'), data);
  run('openssl', ['cms', '-verify', '-inform', 'DER', '-in', join(dir, 'sig.der'), '-binary', '-content', join(dir, 'd.txt'), '-CAfile', join(dir, 'c.pem'), '-purpose', 'any', '-out', '/dev/null']);
  assert.ok(readFileSync(join(dir, 'sig.der')).length > 500);
});
