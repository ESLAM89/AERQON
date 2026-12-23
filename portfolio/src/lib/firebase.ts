import "server-only";
import { getApps, initializeApp, cert, type App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { parseServiceAccount, usesEmulators } from "@/lib/env";

/** Every admin save expires this tag, so visitors see changes on their next request. */
export const CONTENT_TAG = "content";

export const bucketName = process.env.FIREBASE_STORAGE_BUCKET || (usesEmulators ? "demo-portfolio.firebasestorage.app" : "");

function app(): App {
  const existing = getApps()[0];
  if (existing) return existing;
  // The SDKs switch to emulators on these variables alone, whatever the credentials say.
  if (process.env.VERCEL && (process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST))
    throw new Error("Emulator variables must not be set on a deployed site");
  if (usesEmulators) return initializeApp({ projectId: "demo-portfolio", storageBucket: bucketName });
  const account = parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
  if (!account) throw new Error("FIREBASE_SERVICE_ACCOUNT is not set");
  return initializeApp({
    credential: cert({ projectId: account.project_id, clientEmail: account.client_email, privateKey: account.private_key }),
    projectId: account.project_id,
    storageBucket: bucketName,
  });
}

/**
 * These have full access: Firebase rules do not apply to them. Pages and actions
 * get them only through requireAdmin() and adminAction(), which check the owner first.
 * `server-only` breaks the build if a browser file imports this one.
 */
export const firestore = (): Firestore => getFirestore(app());
export const auth = () => getAuth(app());
export const files = () => getStorage(app()).bucket();

/** Public address of a stored file. It opens because storage.rules allows reading single files. */
export function fileUrl(path: string) {
  const host = usesEmulators ? `http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}` : "https://firebasestorage.googleapis.com";
  return `${host}/v0/b/${bucketName}/o/${encodeURIComponent(path)}?alt=media`;
}

type SignIn = { ok: true; idToken: string; uid: string } | { ok: false; reason: "credentials" | "rateLimited" };

/** Checks an e-mail and password with Firebase Auth. The Admin SDK has no call for this. */
export async function verifyPassword(email: string, password: string): Promise<SignIn> {
  const host = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const base = usesEmulators ? `http://${host}/identitytoolkit.googleapis.com` : "https://identitytoolkit.googleapis.com";
  const res = await fetch(`${base}/v1/accounts:signInWithPassword?key=${process.env.FIREBASE_API_KEY || "emulator"}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
    cache: "no-store",
    signal: AbortSignal.timeout(10_000),
  });
  const body = await res.json().catch(() => null);
  if (res.ok) return { ok: true, idToken: body.idToken, uid: body.localId };
  const code = String(body?.error?.message ?? res.status);
  if (/^(INVALID_LOGIN_CREDENTIALS|INVALID_PASSWORD|EMAIL_NOT_FOUND|USER_DISABLED|INVALID_EMAIL)/.test(code)) return { ok: false, reason: "credentials" };
  if (code.startsWith("TOO_MANY_ATTEMPTS")) return { ok: false, reason: "rateLimited" };
  throw new Error(`Firebase Auth refused the request: ${code}`);
}
