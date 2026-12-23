import "server-only";
import type { SupabaseClient } from "@supabase/supabase-js";
import { throwDb } from "@/lib/auth/action";
import { fileUrl } from "@/lib/content";
import { kindOf, type MediaItem } from "@/lib/media";
import type { Database } from "@/types/database";

type Db = SupabaseClient<Database>;
export const MEDIA_PAGE = 24;

export async function queryMedia(db: Db, { q, kind, folder, page = 1 }: { q?: string; kind?: string; folder?: string; page?: number }) {
  let query = db.from("media_library").select("*", { count: "exact" }).order("created_at", { ascending: false });
  if (q?.trim()) query = query.ilike("file_name", `%${q.trim().replace(/[\\%_]/g, (c) => `\\${c}`)}%`);
  if (kind === "image") query = query.eq("bucket", "media");
  if (kind === "document") query = query.eq("bucket", "documents");
  if (folder) query = query.eq("folder", folder);
  const { data, error, count } = await query.range((page - 1) * MEDIA_PAGE, page * MEDIA_PAGE - 1);
  // Asking for a page past the end is an empty page, not a failure.
  if (error && error.code !== "PGRST103") throwDb(error);
  const rows = data ?? [];
  const used = await db.rpc("media_in_use", { ids: rows.map((r) => r.id) });
  throwDb(used.error);
  const inUse = new Set(used.data);
  const items: MediaItem[] = rows.map((r) => ({
    id: r.id, url: fileUrl(r), name: r.file_name, mime: r.mime_type, size: r.size_bytes, folder: r.folder,
    width: r.width, height: r.height, createdAt: r.created_at, inUse: inUse.has(r.id),
  }));
  return { items, total: count ?? 0 };
}

/** Deletes library rows, then their files. A row something still references is kept, and so is its file. */
export async function removeMedia(db: Db, ids: string[]) {
  let removed = 0;
  for (const id of ids) {
    const { data, error } = await db.from("media_library").delete().eq("id", id).select("bucket, path").maybeSingle();
    if (error?.code === "23503") continue;
    throwDb(error);
    if (!data) continue;
    removed++;
    const file = await db.storage.from(data.bucket).remove([data.path]);
    if (file.error) console.error(`File left in storage: ${data.bucket}/${data.path}`, file.error);
  }
  return removed;
}

export const mediaRefOf = (m: { id: string; bucket: string; path: string; file_name: string; mime_type: string } | null) =>
  m && kindOf(m.mime_type) ? { id: m.id, url: fileUrl(m), name: m.file_name, mime: m.mime_type } : null;
