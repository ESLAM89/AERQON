import "server-only";
import { createHmac } from "node:crypto";
import { headers } from "next/headers";
import { serviceClient } from "@/lib/supabase/service";

/** Keyed hash of the caller's IP address: the address itself is never stored. */
async function callerKey() {
  const h = await headers();
  const ip = h.get("x-real-ip") ?? h.get("x-forwarded-for")?.split(",")[0]?.trim() ?? "unknown";
  return createHmac("sha256", process.env.SUPABASE_SECRET_KEY ?? "").update(ip).digest("hex").slice(0, 32);
}

/** True while the caller is within the limit. Counted in the database, shared by all instances. */
export async function withinLimit(bucket: string, max: number, windowSeconds: number, key?: string) {
  const { data, error } = await serviceClient().rpc("hit_rate_limit", {
    p_bucket: bucket,
    p_key: key ?? (await callerKey()),
    p_max: max,
    p_window_seconds: windowSeconds,
  });
  if (error) throw new Error(`Rate limiter unavailable: ${error.message}`);
  return data === true;
}
