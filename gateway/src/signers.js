// Signing backends: the company's e-seal USB token (PKCS#11) or a PEM key file (testing / preprod).
import { createPrivateKey, sign as cryptoSign, X509Certificate } from 'node:crypto';
import { readFileSync } from 'node:fs';

import { pemToDer } from './der.js';

function describe(certDer) {
  const c = new X509Certificate(certDer);
  return { subject: c.subject, issuer: c.issuer, validFrom: c.validFrom, validTo: c.validTo, serial: c.serialNumber, expired: new Date(c.validTo) < new Date() };
}

/** Private key + certificate as PEM files (export from a .pfx with OpenSSL, see README). */
export function pemSigner({ keyFile, certFile, keyPassphrase }) {
  const key = createPrivateKey({ key: readFileSync(keyFile), passphrase: keyPassphrase || undefined });
  const certDer = pemToDer(readFileSync(certFile, 'utf8'));
  const keyType = key.asymmetricKeyType === 'ec' ? 'ec' : 'rsa';
  return {
    kind: 'pem',
    certDer,
    keyType,
    info: () => describe(certDer),
    sign: (data) => cryptoSign('sha256', data, key),
    close() {},
  };
}

/**
 * USB token / smart card through its PKCS#11 driver (e.g. ePass2003: eps2003csp11.dll / libcastle.so).
 * The certificate is the first one with a matching private key, or the one whose label contains `certLabel`.
 */
export async function pkcs11Signer({ library, pin, slot = 0, certLabel = '' }) {
  let mod;
  try {
    mod = (await import('pkcs11js')).default;
  } catch {
    throw new Error('حزمة pkcs11js غير مثبتة. شغّل: npm install pkcs11js (تحتاج أدوات البناء Visual Studio Build Tools على ويندوز)');
  }
  const p = new mod.PKCS11();
  p.load(library);
  p.C_Initialize();
  const slots = p.C_GetSlotList(true);
  if (!slots.length) throw new Error('لم يتم العثور على التوكن. تأكد من توصيله وتثبيت التعريف');
  if (slot >= slots.length) throw new Error(`رقم الفتحة ${slot} غير موجود (عدد الفتحات ${slots.length})`);
  const session = p.C_OpenSession(slots[slot], mod.CKF_SERIAL_SESSION | mod.CKF_RW_SESSION);
  try {
    p.C_Login(session, mod.CKU_USER, pin);
  } catch (e) {
    const code = String(e.message || e);
    p.C_CloseSession(session);
    p.C_Finalize();
    if (code.includes('PIN_INCORRECT')) throw new Error('الرقم السري للتوكن غير صحيح. تنبيه: تكرار الخطأ يقفل التوكن، راجع PKCS11_PIN قبل المحاولة مرة أخرى.');
    if (code.includes('PIN_LOCKED')) throw new Error('التوكن مقفول بسبب تكرار الرقم السري الخطأ. تواصل مع جهة إصدار الختم لفكه.');
    if (code.includes('USER_ALREADY_LOGGED_IN')) throw new Error('التوكن مستخدم من برنامج آخر. أغلق برامج التوقيع الأخرى ثم أعد التشغيل.');
    throw new Error(`تعذر الدخول إلى التوكن: ${code}`);
  }

  const find = (template) => {
    p.C_FindObjectsInit(session, template);
    const out = [];
    for (;;) {
      const r = p.C_FindObjects(session, 1);
      const h = Array.isArray(r) ? r[0] : r;
      if (!h) break;
      out.push(h);
    }
    p.C_FindObjectsFinal(session);
    return out;
  };

  const certs = find([{ type: mod.CKA_CLASS, value: mod.CKO_CERTIFICATE }]).map((h) => {
    const [value, id, label] = p.C_GetAttributeValue(session, h, [{ type: mod.CKA_VALUE }, { type: mod.CKA_ID }, { type: mod.CKA_LABEL }]);
    return { der: Buffer.from(value.value), id: Buffer.from(id.value || []), label: String(label.value || '') };
  });
  let chosen;
  for (const c of certs) {
    if (certLabel && !c.label.includes(certLabel)) continue;
    const keys = find([{ type: mod.CKA_CLASS, value: mod.CKO_PRIVATE_KEY }, { type: mod.CKA_ID, value: c.id }]);
    if (keys.length) {
      chosen = { ...c, key: keys[0] };
      break;
    }
  }
  if (!chosen) throw new Error(`لا توجد شهادة على التوكن لها مفتاح خاص${certLabel ? ` باسم ${certLabel}` : ''}`);
  const [keyTypeAttr] = p.C_GetAttributeValue(session, chosen.key, [{ type: mod.CKA_KEY_TYPE }]);
  const kt = Buffer.from(keyTypeAttr.value); // CK_ULONG: 4 or 8 bytes, little-endian on Windows / Linux x86
  const keyType = Number(kt.length >= 8 ? kt.readBigUInt64LE(0) : kt.readUInt32LE(0)) === mod.CKK_EC ? 'ec' : 'rsa';

  return {
    kind: 'pkcs11',
    certDer: chosen.der,
    keyType,
    certificates: certs.map((c) => ({ label: c.label, ...describe(c.der) })),
    info: () => ({ label: chosen.label, ...describe(chosen.der) }),
    sign(data) {
      const mech = keyType === 'ec' ? mod.CKM_ECDSA_SHA256 : mod.CKM_SHA256_RSA_PKCS;
      p.C_SignInit(session, { mechanism: mech }, chosen.key);
      const sig = Buffer.from(p.C_Sign(session, data, Buffer.alloc(1024)));
      return keyType === 'ec' ? rawEcdsaToDer(sig) : sig;
    },
    close() {
      try {
        p.C_Logout(session);
        p.C_CloseSession(session);
        p.C_Finalize();
      } catch {
        /* already closed */
      }
    },
  };
}

/** PKCS#11 returns ECDSA as r||s; CMS needs DER SEQUENCE { INTEGER r, INTEGER s }. */
function rawEcdsaToDer(raw) {
  const half = raw.length / 2;
  const enc = (b) => {
    let i = 0;
    while (i < b.length - 1 && b[i] === 0) i++;
    b = b.subarray(i);
    if (b[0] & 0x80) b = Buffer.concat([Buffer.from([0]), b]);
    return Buffer.concat([Buffer.from([0x02, b.length]), b]);
  };
  const body = Buffer.concat([enc(raw.subarray(0, half)), enc(raw.subarray(half))]);
  return Buffer.concat([Buffer.from([0x30, body.length]), body]);
}

export async function createSigner(cfg) {
  if (cfg.signer === 'pkcs11') return pkcs11Signer(cfg.pkcs11);
  return pemSigner(cfg.pem);
}
