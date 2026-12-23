export type ServiceAccount = { project_id: string; client_email: string; private_key: string };

/** Accepts the key file's JSON as it is, or encoded as base64. */
export function parseServiceAccount(raw: string | undefined): ServiceAccount | null {
  if (!raw?.trim()) return null;
  const text = raw.trim().startsWith("{") ? raw : Buffer.from(raw, "base64").toString("utf8");
  try {
    const { project_id, client_email, private_key } = JSON.parse(text);
    if (project_id && client_email && private_key) return { project_id, client_email, private_key };
  } catch {
    // Falls through: the JSON parser's message would quote the key.
  }
  throw new Error("FIREBASE_SERVICE_ACCOUNT is not a valid service account key");
}

/** Local emulators accept unsigned sessions, so they must never be used by a deployed site. */
export const usesEmulators = Boolean(process.env.FIRESTORE_EMULATOR_HOST) && !process.env.VERCEL;
export const isConfigured = usesEmulators || Boolean(process.env.FIREBASE_SERVICE_ACCOUNT && process.env.FIREBASE_API_KEY && process.env.FIREBASE_STORAGE_BUCKET);

export const siteUrl = (
  process.env.NEXT_PUBLIC_SITE_URL ||
  (process.env.VERCEL_PROJECT_PRODUCTION_URL
    ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}`
    : "http://localhost:3000")
).replace(/\/$/, "");
