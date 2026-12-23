"use server";
import { randomUUID } from "node:crypto";
import { refresh } from "next/cache";
import { headers } from "next/headers";
import { z } from "zod";
import { ActionError, adminAction } from "@/lib/auth/action";
import { siteUrl } from "@/lib/env";
import { files } from "@/lib/firebase";
import { checkFile, folders, kindOf, mediaKinds, sniffExtension, type MediaItem } from "@/lib/media";
import { queryMedia, removeMedia, toMediaItem } from "@/lib/media-store";
import { now } from "@/lib/store";
import { uuid } from "@/lib/validations/shared";
import type { MediaDoc } from "@/types/content";

/** Step 1: check the request and hand out a one-time address for this exact path. */
export async function createUpload(input: { type: string; size: number; folder: string }) {
  return adminAction(
    z.object({ type: z.string(), size: z.number().int(), folder: z.enum(folders) }),
    input,
    async ({ type, size, folder }) => {
      const problem = checkFile({ type, size });
      if (problem) throw new ActionError(problem);
      const rule = mediaKinds[kindOf(type)!];
      const path = `${rule.area}/${folder}/${new Date().toISOString().slice(0, 7)}/${randomUUID()}.${rule.types[type]}`;
      // Google answers the browser's upload only for the page this address was made for.
      const [url] = await files().file(path).createResumableUpload({
        origin: (await headers()).get("origin") ?? siteUrl,
        metadata: { contentType: type, contentLength: size, cacheControl: "public, max-age=31536000, immutable" },
      });
      return { path, url };
    },
    { refreshSite: false },
  );
}

const finalize = z.object({
  path: z.string().regex(/^(media|documents)\/[a-z]+\/\d{4}-\d{2}\/[0-9a-f-]{36}\.[a-z]{3,4}$/),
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
    async ({ path, name, folder, width, height }, { db }): Promise<MediaItem> => {
      const file = files().file(path);
      if (!(await file.exists())[0]) throw new ActionError("upload");
      const [info] = await file.getMetadata();
      const mime = info.contentType ?? "";
      const size = Number(info.size ?? 0);
      const [head] = await file.download({ start: 0, end: 63, validation: false });
      const actual = sniffExtension(new Uint8Array(head).slice(0, 64));
      const kind = kindOf(mime);
      const problem = checkFile({ type: mime, size }) ?? (kind && mediaKinds[kind].types[mime] === actual ? null : "fileType");
      if (problem) {
        await file.delete({ ignoreNotFound: true });
        throw new ActionError(problem);
      }
      const row: MediaDoc = { path, file_name: name, mime_type: mime, size_bytes: size, width, height, folder, created_at: now(), updated_at: now() };
      const id = randomUUID();
      try {
        // Images open in the page; a CV is saved under its own name.
        if (kind === "document") await file.setMetadata({ contentDisposition: `attachment; filename*=UTF-8''${encodeURIComponent(name)}` });
        await db.collection("media_library").doc(id).create(row);
      } catch (error) {
        await file.delete({ ignoreNotFound: true });
        throw error;
      }
      return toMediaItem({ ...row, id }, false);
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
