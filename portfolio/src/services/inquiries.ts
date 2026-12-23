"use server";
import { randomUUID } from "node:crypto";
import { after } from "next/server";
import { isLocale } from "@/i18n/config";
import { getSettings } from "@/lib/content";
import { countryCodes } from "@/lib/countries";
import { notifyOwner } from "@/lib/notify";
import { withinLimit } from "@/lib/rate-limit";
import { firestore } from "@/lib/firebase";
import { now } from "@/lib/store";
import { inquirySchema, type InquiryInput } from "@/lib/validations/inquiry";
import type { InquiryDoc } from "@/types/content";

type Result = { ok: true } | { ok: false; error: "invalid" | "rateLimited" | "server" };

/** `trap` is a hidden field people never see; `elapsed` is how long the form was open. */
export async function submitInquiry(input: InquiryInput, meta: { locale: string; trap: string; elapsed: number }): Promise<Result> {
  try {
    // Bots get the same answer as people, so they learn nothing.
    if (meta?.trap || !(meta?.elapsed > 2500)) return { ok: true };

    const parsed = inquirySchema.safeParse(input);
    if (!parsed.success || !countryCodes.has(parsed.data.country) || !isLocale(meta.locale)) return { ok: false, error: "invalid" };
    if (!(await getSettings()).formEnabled) return { ok: false, error: "server" };

    // Per connection, then per site so a distributed flood is capped too.
    if (!(await withinLimit("inquiry", 5, 3600)) || !(await withinLimit("inquiry-all", 200, 86400, "all")))
      return { ok: false, error: "rateLimited" };

    const id = randomUUID();
    const doc: InquiryDoc = { ...parsed.data, locale: meta.locale, status: "new", is_read: false, created_at: now(), updated_at: now() };
    await firestore().collection("inquiries").doc(id).create(doc);

    after(() => notifyOwner(id, parsed.data));
    return { ok: true };
  } catch (error) {
    console.error("submitInquiry failed", error);
    return { ok: false, error: "server" };
  }
}
