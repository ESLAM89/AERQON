import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

import { FirebaseAuth } from '../src/auth.js';
import { loadConfig } from '../src/config.js';
import { EtaClient } from '../src/eta-client.js';
import { etaSerialize } from '../src/eta-serialize.js';
import { createGateway } from '../src/server.js';
import { pemSigner } from '../src/signers.js';
import { SubmissionStore } from '../src/store.js';
import { firebaseToken, hasOpenssl, makeCert, mockServices } from './helpers.js';

const fixture = (await import('./fixtures/eta_document.json', { with: { type: 'json' } })).default;
let svc, gw, base, seal, idKey, received;

before(async () => {
  if (!hasOpenssl) return;
  seal = makeCert('rsa', 'Company Seal');
  idKey = makeCert('rsa', 'Google Test');
  received = [];
  svc = await mockServices({
    certPem: idKey.certPem,
    members: { 'T1/u1': { role: 'accountant' }, 'T1/u2': { role: 'lab' }, 'T1/u3': { role: 'manager', active: false } },
    onSubmit: (docs) => {
      received.push(...docs);
      if (docs[0].internalID === 'BAD') {
        return { submissionId: 'S2', acceptedDocuments: [], rejectedDocuments: [{ internalId: 'BAD', error: { message: 'Validation error', details: [{ target: 'receiver.id', message: 'Invalid RIN' }] } }] };
      }
      return null;
    },
  });
  const cfg = loadConfig({
    ETA_ENV: 'preprod', ETA_ID_URL: svc.base, ETA_API_URL: svc.base, ETA_CLIENT_ID: 'id', ETA_CLIENT_SECRET: 'secret',
    ETA_TAXPAYER_ID: '123456789', FIREBASE_PROJECT_ID: 'aerqon-test', ALLOWED_TENANTS: 'T1',
    GOOGLE_CERTS_URL: `${svc.base}/certs`, FIRESTORE_URL: svc.base,
  });
  gw = createGateway({
    cfg,
    signer: pemSigner({ keyFile: seal.keyFile, certFile: seal.certFile }),
    eta: new EtaClient(cfg.eta),
    auth: new FirebaseAuth(cfg.auth),
    store: new SubmissionStore(mkdtempSync(join(tmpdir(), 'gw-data-'))),
    log: { error() {} },
  });
  await new Promise((r) => gw.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${gw.address().port}`;
});

after(async () => {
  gw?.close();
  await svc?.close();
});

const post = (path, body, token) =>
  fetch(`${base}${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, body: JSON.stringify(body) });
const tok = (o) => firebaseToken(idKey.keyPem, o);
const submission = (over = {}) => ({ tenantId: 'T1', invoiceId: 'INV1', environment: 'preprod', hash: fixture.hash, document: fixture.document, ...over });

test('signs, submits and returns the ETA ids; ETA receives a verifiable signature', { skip: !hasOpenssl }, async () => {
  const res = await post('/documents', submission(), tok());
  const body = await res.json();
  assert.equal(res.status, 200, JSON.stringify(body));
  assert.deepEqual({ uuid: body.uuid, longId: body.longId, status: body.status }, { uuid: 'UUID1', longId: 'LONG1', status: 'submitted' });
  const sent = received.at(-1);
  assert.equal(sent.signatures[0].signatureType, 'I');
  const dir = mkdtempSync(join(tmpdir(), 'gw-v-'));
  writeFileSync(join(dir, 's.der'), Buffer.from(sent.signatures[0].value, 'base64'));
  writeFileSync(join(dir, 'd.txt'), etaSerialize(sent));
  execFileSync('openssl', ['cms', '-verify', '-inform', 'DER', '-in', join(dir, 's.der'), '-binary', '-content', join(dir, 'd.txt'), '-CAfile', seal.certFile, '-purpose', 'any', '-out', '/dev/null'], { stdio: 'pipe' });
});

test('a retry of the same invoice is idempotent', { skip: !hasOpenssl }, async () => {
  const n = received.length;
  const body = await (await post('/documents', submission(), tok())).json();
  assert.equal(body.uuid, 'UUID1');
  assert.equal(body.duplicate, true);
  assert.equal(received.length, n);
});

test('rejects bad callers', { skip: !hasOpenssl }, async () => {
  assert.equal((await post('/documents', submission())).status, 401);
  assert.equal((await post('/documents', submission(), tok({ aud: 'other-project' }))).status, 401);
  assert.equal((await post('/documents', submission(), tok({ exp: Math.floor(Date.now() / 1000) - 10 }))).status, 401);
  assert.equal((await post('/documents', submission({ tenantId: 'T2' }), tok())).status, 403);
  assert.equal((await post('/documents', submission(), tok({ uid: 'u2' }))).status, 403); // lab role
  assert.equal((await post('/documents', submission(), tok({ uid: 'u3' }))).status, 403); // inactive
  assert.equal((await post('/documents', submission(), tok({ uid: 'nobody' }))).status, 403);
});

test('protects the document and the configuration', { skip: !hasOpenssl }, async () => {
  assert.equal((await post('/documents', submission({ invoiceId: 'X', hash: 'deadbeef' }), tok())).status, 409);
  assert.equal((await post('/documents', submission({ invoiceId: 'X', environment: 'prod' }), tok())).status, 409);
  const foreign = { ...fixture.document, issuer: { ...fixture.document.issuer, id: '999999999' } };
  assert.equal((await post('/documents', submission({ invoiceId: 'X', hash: undefined, document: foreign }), tok())).status, 403);
});

test('ETA rejection comes back as a readable error', { skip: !hasOpenssl }, async () => {
  const doc = { ...fixture.document, internalID: 'BAD' };
  const res = await post('/documents', submission({ invoiceId: 'BAD', hash: undefined, document: doc }), tok());
  assert.equal(res.status, 422);
  assert.match((await res.json()).error, /receiver\.id: Invalid RIN/);
});

test('status and cancellation', { skip: !hasOpenssl }, async () => {
  const st = await (await fetch(`${base}/documents/UUID1?tenantId=T1`, { headers: { Authorization: `Bearer ${tok()}` } })).json();
  assert.equal(st.status, 'invalid');
  assert.match(st.errors, /Total mismatch/);
  assert.equal((await post('/documents/UUID1/cancel', { tenantId: 'T1', reason: 'خطأ في الكمية' }, tok())).status, 200);
  assert.equal((await post('/documents/UUID1/cancel', { tenantId: 'T1' }, tok())).status, 400);
});

test('health shows the signing certificate', { skip: !hasOpenssl }, async () => {
  const h = await (await fetch(`${base}/health`)).json();
  assert.equal(h.ok, true);
  assert.match(h.certificate.subject, /Company Seal/);
});
