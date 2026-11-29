#!/usr/bin/env node
// AERQON e-invoice signing gateway.
//   POST /documents                 sign (CAdES-BES) + submit one ETA document
//   GET  /documents/:uuid           latest ETA status
//   POST /documents/:uuid/cancel    issuer cancellation
//   GET  /health                    signer certificate and ETA configuration
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

import { AuthError, FirebaseAuth, NoAuth } from './auth.js';
import { cadesBes } from './cades.js';
import { configProblems, loadConfig, loadDotEnv } from './config.js';
import { EtaClient, EtaError, etaErrorText, validationErrors } from './eta-client.js';
import { etaHash, etaSerialize } from './eta-serialize.js';
import { createSigner } from './signers.js';
import { SubmissionStore } from './store.js';

const MAX_BODY = 5 * 1024 * 1024;

class HttpError extends Error {
  constructor(status, message, details) {
    super(message);
    this.status = status;
    this.details = details;
  }
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) {
        reject(new HttpError(413, 'حجم الطلب كبير جداً'));
        req.destroy();
      } else chunks.push(c);
    });
    req.on('end', () => {
      if (!chunks.length) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(new HttpError(400, 'صيغة JSON غير صحيحة'));
      }
    });
    req.on('error', reject);
  });
}

/** Serializes calls to the signer (a PKCS#11 session handles one operation at a time). */
function queue() {
  let tail = Promise.resolve();
  return (fn) => {
    const run = tail.then(fn, fn);
    tail = run.catch(() => {});
    return run;
  };
}

export function createGateway({ cfg, signer, eta, auth, store, log = console }) {
  const serial = queue();
  const bearer = (req) => (/^Bearer\s+(.+)$/i.exec(req.headers.authorization || '') || [])[1] || '';

  async function submit(req) {
    const body = await readJson(req);
    const { tenantId, invoiceId, document } = body;
    if (!document || typeof document !== 'object' || !document.issuer) throw new HttpError(400, 'المستند (document) مفقود');
    if (!invoiceId) throw new HttpError(400, 'invoiceId مفقود');
    const user = await auth.authorize(bearer(req), tenantId);
    if (body.environment && body.environment !== cfg.etaEnv) {
      throw new HttpError(409, `البوابة مضبوطة على بيئة ${cfg.etaEnv === 'prod' ? 'الإنتاج' : 'التجريبية'} بينما التطبيق على بيئة ${body.environment === 'prod' ? 'الإنتاج' : 'التجريبية'}. وحّد الإعداد في الطرفين.`);
    }
    if (cfg.eta.taxpayerId && String(document.issuer.id) !== cfg.eta.taxpayerId) {
      throw new HttpError(403, `رقم التسجيل الضريبي للمصدر (${document.issuer.id}) لا يطابق شهادة هذه البوابة`);
    }
    const doc = { ...document };
    delete doc.signatures;
    const serialized = etaSerialize(doc);
    const hash = etaHash(doc);
    if (body.hash && body.hash !== hash) {
      throw new HttpError(409, 'بصمة المستند لا تطابق ما حسبه التطبيق. حدّث التطبيق ثم أعد الإرسال.', { expected: body.hash, actual: hash });
    }
    const prev = store.get(tenantId, invoiceId);
    if (prev?.uuid && prev.hash === hash) return { ...prev, status: 'submitted', duplicate: true };

    const value = await serial(() => cadesBes(Buffer.from(serialized, 'utf8'), signer));
    doc.signatures = [{ signatureType: 'I', value }];
    store.audit({ event: 'submit', tenantId, invoiceId, internalId: doc.internalID, hash, user: user.email || user.uid });

    let res;
    try {
      res = await eta.submit([doc]);
    } catch (e) {
      if (e instanceof EtaError) throw new HttpError(e.status >= 500 ? 502 : 422, `رفضت المنظومة الطلب: ${e.message}`, e.body);
      throw e;
    }
    const accepted = (res.acceptedDocuments || [])[0];
    if (!accepted) {
      const rej = (res.rejectedDocuments || [])[0];
      store.audit({ event: 'rejected', tenantId, invoiceId, error: rej?.error });
      throw new HttpError(422, `رفضت المنظومة المستند:\n${etaErrorText(rej?.error) || 'بدون تفاصيل'}`, rej?.error);
    }
    const result = { submissionId: res.submissionId || '', uuid: accepted.uuid, longId: accepted.longId || '', hash, status: 'submitted' };
    store.put(tenantId, invoiceId, result);
    store.audit({ event: 'accepted', tenantId, invoiceId, uuid: accepted.uuid });
    return result;
  }

  async function status(req, uuid, url) {
    await auth.authorize(bearer(req), url.searchParams.get('tenantId'));
    const d = await eta.details(uuid);
    const st = String(d.status || 'submitted').toLowerCase();
    return { uuid, status: st, longId: d.longId || '', errors: st === 'invalid' ? validationErrors(d) : undefined };
  }

  async function cancel(req, uuid) {
    const body = await readJson(req);
    const user = await auth.authorize(bearer(req), body.tenantId);
    if (!body.reason || String(body.reason).trim().length < 3) throw new HttpError(400, 'اكتب سبب الإلغاء');
    await eta.cancel(uuid, String(body.reason).trim());
    store.audit({ event: 'cancel', tenantId: body.tenantId, uuid, reason: body.reason, user: user.email || user.uid });
    return { uuid, status: 'cancelled' };
  }

  function health() {
    const cert = signer.info();
    return {
      ok: !cert.expired,
      environment: cfg.etaEnv,
      signer: signer.kind,
      certificate: cert,
      taxpayerId: cfg.eta.taxpayerId || null,
      tenants: cfg.auth.allowedTenants,
    };
  }

  function cors(req, res) {
    const origin = req.headers.origin;
    if (origin && (cfg.allowedOrigins.includes('*') || cfg.allowedOrigins.includes(origin))) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
      res.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type');
      res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    }
  }

  return createServer(async (req, res) => {
    const url = new URL(req.url, 'http://gateway');
    cors(req, res);
    const send = (code, obj) => {
      res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify(obj));
    };
    if (req.method === 'OPTIONS') return send(204, {});
    try {
      const m = /^\/documents\/([^/]+)(\/cancel)?$/.exec(url.pathname);
      if (req.method === 'GET' && url.pathname === '/health') return send(200, health());
      if (req.method === 'POST' && url.pathname === '/documents') return send(200, await submit(req));
      if (m && req.method === 'GET' && !m[2]) return send(200, await status(req, decodeURIComponent(m[1]), url));
      if (m && req.method === 'POST' && m[2]) return send(200, await cancel(req, decodeURIComponent(m[1])));
      return send(404, { error: 'غير موجود' });
    } catch (e) {
      const code = e instanceof HttpError || e instanceof AuthError ? e.status : e instanceof EtaError ? (e.status >= 500 ? 502 : 422) : 500;
      if (code >= 500) log.error(e);
      return send(code, { error: e.message, details: e.details ?? e.body });
    }
  });
}

async function main(argv) {
  loadDotEnv();
  const cfg = loadConfig();
  const problems = configProblems(cfg);
  if (cfg.auth.mode === 'none') console.warn('تحذير: AUTH_MODE=none يسمح لأي جهاز على الشبكة بالتوقيع. للتجربة المحلية فقط.');

  if (argv.includes('--list-token')) {
    const s = await createSigner({ ...cfg, signer: 'pkcs11' });
    console.log(JSON.stringify(s.certificates, null, 2));
    s.close();
    return;
  }
  if (problems.length) {
    console.error(`إعدادات ناقصة في ملف .env:\n- ${problems.join('\n- ')}`);
    process.exit(1);
  }
  const signer = await createSigner(cfg);
  const eta = new EtaClient(cfg.eta);
  const info = signer.info();
  console.log(`الشهادة: ${info.subject}\nصالحة حتى: ${info.validTo}${info.expired ? '  (منتهية!)' : ''}`);

  if (argv.includes('--check')) {
    await eta.accessToken();
    console.log(`تم تسجيل الدخول إلى منظومة ETA (${cfg.etaEnv}) بنجاح. البوابة جاهزة.`);
    signer.close();
    return;
  }
  const auth = cfg.auth.mode === 'none' ? new NoAuth() : new FirebaseAuth(cfg.auth);
  const server = createGateway({ cfg, signer, eta, auth, store: new SubmissionStore(cfg.dataDir) });
  server.listen(cfg.port, cfg.host, () => console.log(`AERQON ETA gateway: http://${cfg.host}:${cfg.port} (${cfg.etaEnv})`));
  const stop = () => {
    signer.close();
    server.close(() => process.exit(0));
  };
  process.on('SIGINT', stop);
  process.on('SIGTERM', stop);
}

if (import.meta.url === pathToFileURL(process.argv[1] || '').href) {
  main(process.argv.slice(2)).catch((e) => {
    console.error(e.message || e);
    process.exit(1);
  });
}
