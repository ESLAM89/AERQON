"use server";
import { randomUUID } from "node:crypto";
import { refresh } from "next/cache";
import { z } from "zod";
import { ActionError, adminAction, throwDb } from "@/lib/auth/action";
import { fileUrl } from "@/lib/content";
import { checkFile, folders, kindOf, mediaKinds, sniffExtension, type MediaItem } from "@/lib/media";
import { queryMedia, removeMedia } from "@/lib/media-store";
import { uuid } from "@/lib/validations/shared";

/** Step 1: check the request and hand out a one-time address for this exact path. */
export async function createUpload(input: { type: string; size: number; folder: string }) {
  return adminAction(
    z.object({ type: z.string(), size: z.number().int(), folder: z.enum(folders) }),
    input,
    async ({ type, size, folder }, { db }) => {
      const problem = checkFile({ type, size });
      if (problem) throw new ActionError(problem);
      const rule = mediaKinds[kindOf(type)!];
      const path = `${folder}/${new Date().toISOString().slice(0, 7)}/${randomUUID()}.${rule.types[type]}`;
      const { data, error } = await db.storage.from(rule.bucket).createSignedUploadUrl(path);
      if (error) throw error;
      return { bucket: rule.bucket, path, url: data.signedUrl };
    },
    { refreshSite: false },
  );
}

const finalize = z.object({
  bucket: z.enum(["media", "documents"]),
  path: z.string().regex(/^[a-z]+\/\d{4}-\d{2}\/[0-9a-f-]{36}\.[a-z]{3,4}$/),
  name: z.string().trim().min(1).transform((v) => v.slice(0, 200)),
  folder: z.enum(folders),
  width: z.number().int().positive().nullable(),
  height: z.number().int().positive().nullable(),
});

/** Step 2: look at what actually arrived in storage before listing it in the library. */
export async function finalizeUpload(input: z.input<typeof finalize>) {
  return adminAction(
    finalize,
    input,
    async ({ bucket, path, name, folder, width, height }, { db, user }): Promise<MediaItem> => {
      const files = db.storage.from(bucket);
      const { data: info, error } = await files.info(path);
      if (error || !info) throw new ActionError("upload");
      const mime = info.contentType ?? "";
      const size = info.size ?? 0;
      const head = await fetch(fileUrl({ bucket, path }), { headers: { Range: "bytes=0-63" }, cache: "no-store" });
      const actual = sniffExtension(new Uint8Array(await head.arrayBuffer()).slice(0, 64));
      const kind = kindOf(mime);
      const problem = checkFile({ type: mime, size }) ?? (kind && mediaKinds[kind].types[mime] === actual ? null : "fileType");
      if (problem) {
        await files.remove([path]);
        throw new ActionError(problem);
      }
      const row = await db
        .from("media_library")
        .insert({ bucket, path, file_name: name, mime_type: mime, size_bytes: size, width, height, folder, uploaded_by: user.id })
        .select("id, created_at")
        .single();
      if (row.error) {
        await files.remove([path]);
        throwDb(row.error);
      }
      return { id: row.data!.id, url: fileUrl({ bucket, path }), name, mime, size, folder, width, height, createdAt: row.data!.created_at, inUse: false };
    },
    { refreshSite: false },
  );
}

export async function listMedia(input: { q?: string; kind?: string; folder?: string; page?: number }) {
  return adminAction(
    z.object({ q: z.string().max(100).optional(), kind: z.string().optional(), folder: z.string().optional(), page: z.number().int().min(1).optional() }),
    input,
    (params, { db }) => queryMedia(db, params),
    { refreshSite: false },
  );
}

export async function deleteMedia(id: string) {
  return adminAction(uuid, id, async (mediaId, { db }) => {
    const removed = await removeMedia(db, [mediaId]);
    if (!removed) throw new ActionError("inUse");
    refresh();
    return null;
  }, { refreshSite: false });
}
