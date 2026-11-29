import { execFileSync } from 'node:child_process';
import { createSign } from 'node:crypto';
import { mkdtempSync, readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

export const hasOpenssl = (() => {
  try {
    execFileSync('openssl', ['version']);
    return true;
  } catch {
    return false;
  }
})();

/** Self-signed key + certificate in a temp folder. */
export function makeCert(kind = 'rsa', cn = 'AERQON Test Seal') {
  const dir = mkdtempSync(join(tmpdir(), 'eta-gw-'));
  const keyFile = join(dir, 'key.pem');
  const certFile = join(dir, 'cert.pem');
  const algo = kind === 'ec' ? ['-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1'] : ['-newkey', 'rsa:2048'];
  execFileSync('openssl', ['req', '-x509', ...algo, '-nodes', '-keyout', keyFile, '-out', certFile, '-days', '30', '-subj', `/C=EG/O=Test Co/CN=${cn}`], { stdio: 'ignore' });
  return { dir, keyFile, certFile, keyPem: readFileSync(keyFile, 'utf8'), certPem: readFileSync(certFile, 'utf8') };
}

const b64url = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');

export function firebaseToken(keyPem, { projectId = 'aerqon-test', uid = 'u1', kid = 'k1', exp = Math.floor(Date.now() / 1000) + 3600, aud } = {}) {
  const now = Math.floor(Date.now() / 1000);
  const head = b64url({ alg: 'RS256', kid, typ: 'JWT' });
  const body = b64url({ iss: `https://securetoken.google.com/${projectId}`, aud: aud ?? projectId, sub: uid, iat: now, exp, email: `${uid}@test.eg` });
  const sig = createSign('RSA-SHA256').update(`${head}.${body}`).sign(keyPem).toString('base64url');
  return `${head}.${body}.${sig}`;
}

/** One HTTP server playing Google certs, Firestore and the ETA identity + API services. */
export async function mockServices({ certPem, members = {}, onSubmit }) {
  const calls = [];
  const server = createServer(async (req, res) => {
    const chunks = [];
    for await (const c of req) chunks.push(c);
    const text = Buffer.concat(chunks).toString('utf8');
    calls.push({ method: req.method, url: req.url, body: text, headers: req.headers });
    const json = (code, o, headers = {}) => {
      res.writeHead(code, { 'Content-Type': 'application/json', ...headers });
      res.end(JSON.stringify(o));
    };
    const u = new URL(req.url, 'http://x');
    if (u.pathname === '/certs') return json(200, { k1: certPem }, { 'Cache-Control': 'public, max-age=600' });
    const fm = /\/documents\/stations\/([^/]+)\/members\/([^/]+)$/.exec(u.pathname);
    if (fm) {
      const m = members[`${fm[1]}/${fm[2]}`];
      return m ? json(200, { fields: { role: { stringValue: m.role }, active: { booleanValue: m.active !== false } } }) : json(403, { error: 'denied' });
    }
    if (u.pathname === '/connect/token') {
      const p = new URLSearchParams(text);
      return p.get('client_secret') === 'secret' ? json(200, { access_token: 'eta-token', expires_in: 3600 }) : json(400, { error: 'invalid_client' });
    }
    if (u.pathname === '/api/v1/documentsubmissions') {
      if (req.headers.authorization !== 'Bearer eta-token') return json(401, {});
      const docs = JSON.parse(text).documents;
      const out = onSubmit ? onSubmit(docs) : null;
      return json(202, out ?? { submissionId: 'SUB1', acceptedDocuments: docs.map((d, i) => ({ uuid: `UUID${i + 1}`, longId: `LONG${i + 1}`, internalId: d.internalID })), rejectedDocuments: [] });
    }
    if (/^\/api\/v1\/documents\/[^/]+\/details$/.test(u.pathname)) {
      return json(200, {
        status: 'Invalid',
        longId: 'LONG1',
        validationResults: { status: 'Invalid', validationSteps: [{ name: 'Tax Calculation', status: 'Invalid', error: { message: 'Total mismatch' } }] },
      });
    }
    if (/^\/api\/v1\/documents\/state\/[^/]+\/state$/.test(u.pathname) && req.method === 'PUT') return json(200, {});
    return json(404, {});
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  return { server, base, calls, close: () => new Promise((r) => server.close(r)) };
}
