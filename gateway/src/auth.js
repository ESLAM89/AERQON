// Checks the caller: a valid Firebase ID token of the AERQON project, issued to an active member of an
// allowed company with a finance role. No Firebase admin key is needed: the token is verified against
// Google's public certificates, and the membership is read from Firestore with the user's own token
// (the security rules let every user read their own membership document).
import { createVerify, X509Certificate } from 'node:crypto';

export class AuthError extends Error {
  constructor(message, status = 401) {
    super(message);
    this.status = status;
  }
}

const b64url = (s) => Buffer.from(s.replace(/-/g, '+').replace(/_/g, '/'), 'base64');

export class FirebaseAuth {
  constructor({ projectId, allowedTenants, allowedRoles, certsUrl, firestoreUrl }, fetchImpl = fetch) {
    Object.assign(this, { projectId, allowedTenants, allowedRoles, certsUrl, firestoreUrl });
    this.fetch = fetchImpl;
    this.certs = null;
    this.certsExpire = 0;
  }

  async publicCerts() {
    if (this.certs && Date.now() < this.certsExpire) return this.certs;
    const res = await this.fetch(this.certsUrl);
    if (!res.ok) throw new AuthError('تعذر جلب مفاتيح Google للتحقق من الدخول', 503);
    const maxAge = Number(/max-age=(\d+)/.exec(res.headers.get('cache-control') || '')?.[1] || 3600);
    this.certs = await res.json();
    this.certsExpire = Date.now() + maxAge * 1000;
    return this.certs;
  }

  /** Returns the verified claims of a Firebase ID token. */
  async verifyIdToken(token) {
    const parts = (token || '').split('.');
    if (parts.length !== 3) throw new AuthError('يجب تسجيل الدخول في التطبيق');
    let header, claims;
    try {
      header = JSON.parse(b64url(parts[0]).toString('utf8'));
      claims = JSON.parse(b64url(parts[1]).toString('utf8'));
    } catch {
      throw new AuthError('رمز الدخول غير صالح');
    }
    if (header.alg !== 'RS256' || !header.kid) throw new AuthError('رمز الدخول غير صالح');
    const certs = await this.publicCerts();
    const pem = certs[header.kid];
    if (!pem) throw new AuthError('رمز الدخول غير معروف، أعد تسجيل الدخول');
    const ok = createVerify('RSA-SHA256').update(`${parts[0]}.${parts[1]}`).verify(new X509Certificate(pem).publicKey, b64url(parts[2]));
    if (!ok) throw new AuthError('توقيع رمز الدخول غير صحيح');
    const now = Math.floor(Date.now() / 1000);
    if (claims.aud !== this.projectId || claims.iss !== `https://securetoken.google.com/${this.projectId}`) {
      throw new AuthError('رمز الدخول لمشروع آخر');
    }
    if (!claims.sub || claims.exp <= now || claims.iat > now + 300) throw new AuthError('انتهت صلاحية الدخول، أعد المحاولة');
    return claims;
  }

  /** Throws unless the user is an active member of `tenantId` with an allowed role. */
  async authorize(idToken, tenantId) {
    const claims = await this.verifyIdToken(idToken);
    if (!tenantId || !this.allowedTenants.includes(tenantId)) throw new AuthError('هذه البوابة غير مخصصة لهذه الشركة', 403);
    const url = `${this.firestoreUrl}/v1/projects/${this.projectId}/databases/(default)/documents/stations/${encodeURIComponent(tenantId)}/members/${encodeURIComponent(claims.sub)}`;
    const res = await this.fetch(url, { headers: { Authorization: `Bearer ${idToken}` } });
    if (!res.ok) throw new AuthError('المستخدم ليس عضواً في هذه الشركة', 403);
    const f = (await res.json()).fields || {};
    const roles = [f.role?.stringValue, ...(f.roles?.arrayValue?.values || []).map((v) => v.stringValue)].filter(Boolean);
    if (f.active?.booleanValue !== true) throw new AuthError('حساب المستخدم موقوف في الشركة', 403);
    if (!roles.some((r) => this.allowedRoles.includes(r))) throw new AuthError('الإرسال للمنظومة متاح للمدير والمحاسب فقط', 403);
    return { uid: claims.sub, email: claims.email || '', roles };
  }
}

export class NoAuth {
  async authorize() {
    return { uid: 'local', email: '', roles: ['manager'] };
  }
}
