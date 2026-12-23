import "server-only";
import type { Firestore } from "firebase-admin/firestore";
import { files, fileUrl } from "@/lib/firebase";
import { kindOf, type MediaItem } from "@/lib/media";
import { mediaInUse, rowOf, type Row } from "@/lib/store";
import type { MediaDoc } from "@/types/content";

export const MEDIA_PAGE = 24;

export const toMediaItem = (m: Row<MediaDoc>, inUse: boolean): MediaItem => ({
  id: m.id, url: fileUrl(m.path), name: m.file_name, mime: m.mime_type, size: m.size_bytes, folder: m.folder,
  width: m.width, height: m.height, createdAt: m.created_at, inUse,
});

export async function queryMedia(db: Firestore, { q, kind, folder, page = 1 }: { q?: string; kind?: string; folder?: string; page?: number }) {
  const [{ docs }, used] = await Promise.all([db.collection("media_library").orderBy("created_at", "desc").get(), mediaInUse(db)]);
  const term = q?.trim().toLowerCase();
  const matches = docs
    .map((d) => rowOf<MediaDoc>(d)!)
    .filter((m) => (!term || m.file_name.toLowerCase().includes(term)) && (!kind || kindOf(m.mime_type) === kind) && (!folder || m.folder === folder));
  return { items: matches.slice((page - 1) * MEDIA_PAGE, page * MEDIA_PAGE).map((m) => toMediaItem(m, used.has(m.id))), total: matches.length };
}

/** Deletes library entries, then their files. An entry something still refers to is kept, and so is its file. */
export async function removeMedia(db: Firestore, ids: string[]) {
  const removed = await db.runTransaction(async (tx) => {
    const used = await mediaInUse(db, tx);
    const free = ids.filter((id) => !used.has(id)).map((id) => db.collection("media_library").doc(id));
    const docs = free.length ? await tx.getAll(...free) : [];
    const rows = docs.flatMap((d) => rowOf<MediaDoc>(d) ?? []);
    for (const row of rows) tx.delete(db.collection("media_library").doc(row.id));
    return rows;
  });
  await Promise.all(
    removed.map((m) => files().file(m.path).delete({ ignoreNotFound: true }).catch((error) => console.error(`File left in storage: ${m.path}`, error))),
  );
  return removed.length;
}

export const mediaRefOf = (m: Row<MediaDoc> | null | undefined) =>
  m && kindOf(m.mime_type) ? { id: m.id, url: fileUrl(m.path), name: m.file_name, mime: m.mime_type } : null;
