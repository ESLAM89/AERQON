import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { countryCodes } from "@/lib/countries";
import { likePattern } from "@/lib/text";
import { inquiryStatuses, projectTypes, type InquiryStatus } from "@/lib/validations/inquiry";
import type { Database } from "@/types/database";

export type InquiryFilters = { q: string; status: string; country: string; type: string; from: string; to: string };

/** Reads filters from an address; anything unexpected is dropped. Shared by the list and the CSV export. */
export function readInquiryFilters(get: (key: string) => unknown): InquiryFilters {
  const one = (key: string, valid: (v: string) => boolean) => {
    const v = get(key);
    return typeof v === "string" && valid(v) ? v : "";
  };
  const isDate = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v));
  return {
    q: one("q", (v) => v.length <= 100).trim(),
    status: one("status", (v) => inquiryStatuses.includes(v as InquiryStatus)),
    country: one("country", (v) => countryCodes.has(v)),
    type: one("type", (v) => projectTypes.includes(v as never)),
    from: one("from", isDate),
    to: one("to", isDate),
  };
}

export function inquiryQuery(db: SupabaseClient<Database>, f: InquiryFilters) {
  let query = db.from("inquiries").select("*", { count: "exact" }).order("created_at", { ascending: false });
  if (f.q) {
    const term = likePattern(f.q);
    query = query.or(["name", "company", "email", "phone", "message"].map((c) => `${c}.ilike.${term}`).join(","));
  }
  if (f.status) query = query.eq("status", f.status as InquiryStatus);
  if (f.country) query = query.eq("country", f.country);
  if (f.type) query = query.eq("project_type", f.type);
  if (f.from) query = query.gte("created_at", `${f.from}T00:00:00Z`);
  if (f.to) query = query.lt("created_at", new Date(Date.parse(f.to) + 86_400_000).toISOString());
  return query;
}
