import "server-only";
import { createHmac } from "node:crypto";
import { headers } from "next/headers";
import { firestore } from "@/lib/firebase";

/** Keyed hash of the caller's IP address: the address itself is never stored. */
async function callerKey() {
  const h = await headers();
  const ip = h.get("x-real-ip") ?? h.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "unknown";
  return createHmac("sha256", process.env.FIREBASE_SERVICE_ACCOUNT ?? "local").update(ip).digest("hex").slice(0, 32);
}

/** True while the caller is within the limit. Counted in the database, shared by all instances. */
export async function withinLimit(bucket: string, max: number, windowSeconds: number, key?: string) {
  const db = firestore();
  const counters = db.collection("rate_limits");
  const window = Math.floor(Date.now() / 1000 / windowSeconds);
  const ref = counters.doc(`${bucket}:${key ?? (await callerKey())}:${window}`);
  const hits = await db.runTransaction(async (tx) => {
    const n = ((await tx.get(ref)).get("hits") ?? 0) + 1;
    // Past the limit there is nothing to count, so a flood costs reads and not writes.
    if (n <= max + 1) tx.set(ref, { hits: n, expires_at: (window + 1) * windowSeconds });
    return n;
  });
  if (hits === 1) {
    const old = await counters.where("expires_at", "<", Math.floor(Date.now() / 1000)).limit(20).get();
    await Promise.all(old.docs.map((d) => d.ref.delete()));
  }
  return hits <= max;
}
