"use client";
import { Copy, Trash2 } from "lucide-react";
import { useRouter } from "next/navigation";
import { useCallback, useState } from "react";
import { toast } from "sonner";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Label, Select } from "@/components/ui/input";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import { folders, type Folder, type MediaItem } from "@/lib/media";
import { formatBytes } from "@/lib/text";
import { deleteMedia } from "@/services/admin/media";
import { ConfirmDialog, EmptyState, LocalTime } from "./bits";
import { Dropzone, Thumb } from "./media-picker";

export function MediaUploader() {
  const { t } = useAdminI18n();
  const router = useRouter();
  const [folder, setFolder] = useState<Folder>("general");
  const done = useCallback((item: MediaItem) => { toast.success(`${t("uploaded")}: ${item.name}`); router.refresh(); }, [t, router]);
  return (
    <div className="mb-6 rounded-card border bg-surface p-4">
      <div className="mb-3 flex flex-wrap items-center gap-3">
        <Label htmlFor="folder">{t("folder")}</Label>
        <div className="w-44"><Select id="folder" className="h-9" value={folder} onChange={(e) => setFolder(e.target.value as Folder)}>{folders.map((f) => <option key={f} value={f}>{t(f)}</option>)}</Select></div>
      </div>
      <Dropzone folder={folder} onUploaded={done} />
      <p className="mt-3 text-sm text-muted">{t("publicFiles")}</p>
    </div>
  );
}

export function MediaGrid({ items, filtered }: { items: MediaItem[]; filtered: boolean }) {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  const [deleting, setDeleting] = useState<MediaItem | null>(null);
  if (!items.length) return <EmptyState>{t(filtered ? "noMatches" : "noMedia")}</EmptyState>;
  return (
    <>
      <ul className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">
        {items.map((m) => (
          <li key={m.id} className="flex flex-col overflow-hidden rounded-card border bg-surface">
            <a href={m.url} target="_blank" rel="noopener" aria-label={`${t("preview")}: ${m.name}`} className="relative block aspect-[4/3] bg-ink/5"><Thumb url={m.url} mime={m.mime} sizes="280px" /></a>
            <div className="flex flex-1 flex-col p-3">
              <bdi className="truncate text-sm font-medium" title={m.name}>{m.name}</bdi>
              <p className="mt-1 text-xs text-muted"><bdi>{formatBytes(m.size)}</bdi>{m.width && <bdi dir="ltr" className="ms-2">{m.width}×{m.height}</bdi>}</p>
              <p className="text-xs text-muted"><LocalTime value={m.createdAt} /></p>
              <div className="mt-2 flex items-center">
                <Badge tone={m.inUse ? "success" : "neutral"} className="me-auto">{t(m.inUse ? "inUse" : "unused")}</Badge>
                <Button variant="ghost" size="icon-sm" aria-label={`${t("copyUrl")}: ${m.name}`} onClick={async () => { await navigator.clipboard.writeText(m.url); toast.success(t("copied")); }}><Copy /></Button>
                <Button variant="ghost" size="icon-sm" className="text-danger" aria-label={`${t("delete")}: ${m.name}`} disabled={m.inUse} onClick={() => setDeleting(m)}><Trash2 /></Button>
              </div>
            </div>
          </li>
        ))}
      </ul>
      <ConfirmDialog open={deleting !== null} onOpenChange={(o) => !o && setDeleting(null)} pending={pending} title={t("deleteItem", { name: deleting?.name ?? "" })} text={t("cannotUndo")} confirmLabel={t("delete")}
        onConfirm={async () => { if (deleting && (await run(() => deleteMedia(deleting.id), t("deleted"))).ok) setDeleting(null); }} />
    </>
  );
}
