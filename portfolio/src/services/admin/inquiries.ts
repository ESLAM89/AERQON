"use server";
import { refresh } from "next/cache";
import { z } from "zod";
import { adminAction, throwDb } from "@/lib/auth/action";
import { inquiryStatuses } from "@/lib/validations/inquiry";
import { requiredText, uuid } from "@/lib/validations/shared";

const privately = { refreshSite: false }; // Inquiries never appear on the public site.

export async function updateInquiry(id: string, patch: { status?: string; is_read?: boolean }) {
  const schema = z.object({ id: uuid, patch: z.object({ status: z.enum(inquiryStatuses).optional(), is_read: z.boolean().optional() }) });
  return adminAction(schema, { id, patch }, async (v, { db }) => {
    throwDb((await db.from("inquiries").update(v.patch).eq("id", v.id).select("id").single()).error);
    refresh();
    return null;
  }, privately);
}

export async function addNote(inquiryId: string, body: string) {
  return adminAction(z.object({ inquiryId: uuid, body: requiredText(4000) }), { inquiryId, body }, async (v, { db, user }) => {
    throwDb((await db.from("inquiry_notes").insert({ inquiry_id: v.inquiryId, body: v.body, author_id: user.id })).error);
    refresh();
    return null;
  }, privately);
}

export async function deleteNote(id: string) {
  return adminAction(uuid, id, async (noteId, { db }) => {
    throwDb((await db.from("inquiry_notes").delete().eq("id", noteId)).error);
    refresh();
    return null;
  }, privately);
}

export async function deleteInquiry(id: string) {
  return adminAction(uuid, id, async (inquiryId, { db }) => {
    throwDb((await db.from("inquiries").delete().eq("id", inquiryId).select("id").single()).error);
    return null;
  }, privately);
}
