// Configuration from environment variables, optionally loaded from a `.env` file next to package.json.
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');

export function loadDotEnv(file = join(ROOT, '.env')) {
  if (!existsSync(file)) return;
  for (const line of readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = /^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/.exec(line);
    if (!m || line.trim().startsWith('#')) continue;
    let v = m[2];
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1);
    if (process.env[m[1]] === undefined) process.env[m[1]] = v;
  }
}

const ETA_URLS = {
  preprod: { id: 'https://id.preprod.eta.gov.eg', api: 'https://api.preprod.invoicing.eta.gov.eg' },
  prod: { id: 'https://id.eta.gov.eg', api: 'https://api.invoicing.eta.gov.eg' },
};

const list = (v) => (v || '').split(',').map((s) => s.trim()).filter(Boolean);

export function loadConfig(env = process.env) {
  const etaEnv = env.ETA_ENV === 'prod' ? 'prod' : 'preprod';
  const cfg = {
    port: Number(env.PORT || 8787),
    host: env.HOST || '127.0.0.1',
    etaEnv,
    eta: {
      idUrl: env.ETA_ID_URL || ETA_URLS[etaEnv].id,
      apiUrl: env.ETA_API_URL || ETA_URLS[etaEnv].api,
      clientId: env.ETA_CLIENT_ID || '',
      clientSecret: env.ETA_CLIENT_SECRET || '',
      taxpayerId: env.ETA_TAXPAYER_ID || '', // when set, only documents issued by this RIN are signed
    },
    signer: env.SIGNER === 'pkcs11' ? 'pkcs11' : 'pem',
    pkcs11: {
      library: env.PKCS11_LIBRARY || '',
      pin: env.PKCS11_PIN || '',
      slot: Number(env.PKCS11_SLOT || 0),
      certLabel: env.PKCS11_CERT_LABEL || '',
    },
    pem: { keyFile: env.SIGN_KEY_FILE || '', certFile: env.SIGN_CERT_FILE || '', keyPassphrase: env.SIGN_KEY_PASSPHRASE || '' },
    auth: {
      mode: env.AUTH_MODE === 'none' ? 'none' : 'firebase',
      projectId: env.FIREBASE_PROJECT_ID || '',
      allowedTenants: list(env.ALLOWED_TENANTS),
      allowedRoles: list(env.ALLOWED_ROLES || 'manager,generalManager,accountant'),
      certsUrl: env.GOOGLE_CERTS_URL || 'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',
      firestoreUrl: env.FIRESTORE_URL || 'https://firestore.googleapis.com',
    },
    allowedOrigins: list(env.ALLOWED_ORIGINS),
    dataDir: env.DATA_DIR || join(ROOT, 'data'),
  };
  return cfg;
}

/** Arabic list of configuration problems (empty = ready). */
export function configProblems(cfg) {
  const p = [];
  if (!cfg.eta.clientId || !cfg.eta.clientSecret) p.push('ETA_CLIENT_ID و ETA_CLIENT_SECRET مطلوبان (من بوابة المنظومة: تسجيل نظام ERP)');
  if (cfg.signer === 'pkcs11') {
    if (!cfg.pkcs11.library) p.push('PKCS11_LIBRARY مطلوب: مسار ملف تعريف التوكن (مثل C:\\Windows\\System32\\eps2003csp11.dll)');
    if (!cfg.pkcs11.pin) p.push('PKCS11_PIN مطلوب: الرقم السري للتوكن');
  } else if (!cfg.pem.keyFile || !cfg.pem.certFile) {
    p.push('SIGN_KEY_FILE و SIGN_CERT_FILE مطلوبان عند التوقيع بملف (SIGNER=pem)');
  }
  if (cfg.auth.mode === 'firebase') {
    if (!cfg.auth.projectId) p.push('FIREBASE_PROJECT_ID مطلوب للتحقق من مستخدمي التطبيق');
    if (!cfg.auth.allowedTenants.length) p.push('ALLOWED_TENANTS مطلوب: كود الشركة في التطبيق (من شاشة الاشتراك)');
  }
  return p;
}
