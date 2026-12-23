import "server-only";
import type { Firestore, Query } from "firebase-admin/firestore";
import { countryCodes } from "@/lib/countries";
import { rowOf } from "@/lib/store";
import { inquiryStatuses, projectTypes, type InquiryStatus } from "@/lib/validations/inquiry";
import type { InquiryDoc } from "@/types/content";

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

/**
 * Newest first. Firestore cannot search inside text, so with any filter other than
 * dates the matching happens here, over the inquiries of the chosen period.
 */
export async function findInquiries(db: Firestore, f: InquiryFilters, page?: { offset: number; limit: number }) {
  let query: Query = db.collection("inquiries").orderBy("created_at", "desc");
  if (f.from) query = query.where("created_at", ">=", `${f.from}T00:00:00.000Z`);
  if (f.to) query = query.where("created_at", "<", new Date(Date.parse(f.to) + 86_400_000).toISOString());
  const read = async (q: Query) => (await q.get()).docs.map((d) => rowOf<InquiryDoc>(d)!);

  if (page && !f.q && !f.status && !f.country && !f.type) {
    const [rows, count] = await Promise.all([read(query.offset(page.offset).limit(page.limit)), query.count().get()]);
    return { rows, total: count.data().count };
  }
  const term = f.q.toLowerCase();
  const matches = (await read(query)).filter(
    (i) =>
      (!f.status || i.status === f.status) &&
      (!f.country || i.country === f.country) &&
      (!f.type || i.project_type === f.type) &&
      (!term || [i.name, i.company, i.email, i.phone, i.message].some((v) => v.toLowerCase().includes(term))),
  );
  return { rows: page ? matches.slice(page.offset, page.offset + page.limit) : matches, total: matches.length };
}
