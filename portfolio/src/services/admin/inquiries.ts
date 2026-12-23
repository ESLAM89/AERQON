"use server";
import { randomUUID } from "node:crypto";
import { refresh } from "next/cache";
import { z } from "zod";
import { ActionError, adminAction } from "@/lib/auth/action";
import { now } from "@/lib/store";
import { inquiryStatuses } from "@/lib/validations/inquiry";
import { requiredText, uuid } from "@/lib/validations/shared";

const privately = { refreshSite: false }; // Inquiries never appear on the public site.

export async function updateInquiry(id: string, patch: { status?: string; is_read?: boolean }) {
  const schema = z.object({ id: uuid, patch: z.object({ status: z.enum(inquiryStatuses), is_read: z.boolean() }).partial() });
  return adminAction(schema, { id, patch }, async (v, { db }) => {
    await db.collection("inquiries").doc(v.id).update({ ...v.patch, updated_at: now() });
    refresh();
    return null;
  }, privately);
}

export async function addNote(inquiryId: string, body: string) {
  return adminAction(z.object({ inquiryId: uuid, body: requiredText(4000) }), { inquiryId, body }, async (v, { db }) => {
    const inquiry = db.collection("inquiries").doc(v.inquiryId);
    if (!(await inquiry.get()).exists) throw new ActionError("notFound");
    await inquiry.collection("notes").doc(randomUUID()).create({ body: v.body, created_at: now() });
    refresh();
    return null;
  }, privately);
}

export async function deleteNote(inquiryId: string, noteId: string) {
  return adminAction(z.object({ inquiryId: uuid, noteId: uuid }), { inquiryId, noteId }, async (v, { db }) => {
    await db.collection("inquiries").doc(v.inquiryId).collection("notes").doc(v.noteId).delete();
    refresh();
    return null;
  }, privately);
}

export async function deleteInquiry(id: string) {
  return adminAction(uuid, id, async (inquiryId, { db }) => {
    // Takes the notes along: Firestore would leave them behind on a plain delete.
    await db.recursiveDelete(db.collection("inquiries").doc(inquiryId));
    return null;
  }, privately);
}
