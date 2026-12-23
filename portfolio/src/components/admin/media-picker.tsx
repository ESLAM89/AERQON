"use client";
import { Check, FileText, Search, Upload, X } from "lucide-react";
import Image from "next/image";
import { useCallback, useEffect, useRef, useState } from "react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import { useUpload } from "@/hooks/use-upload";
import { mediaKinds, type Folder, type MediaItem, type MediaKind } from "@/lib/media";
import type { MediaRef } from "@/lib/validations/shared";
import { cn } from "@/lib/utils";
import { listMedia } from "@/services/admin/media";

export function Dropzone({ folder, kind, multiple = true, onUploaded }: {
  folder: Folder; kind?: MediaKind; multiple?: boolean; onUploaded: (item: MediaItem) => void;
}) {
  const { t } = useAdminI18n();
  const { uploads, upload, dismiss } = useUpload(folder, onUploaded, kind);
  const input = useRef<HTMLInputElement>(null);
  const [over, setOver] = useState(false);
  const types = (kind ? [kind] : (["image", "document"] as const)).flatMap((k) => Object.keys(mediaKinds[k].types));

  return (
    <div>
      <div
        onDragOver={(e) => { e.preventDefault(); setOver(true); }}
        onDragLeave={() => setOver(false)}
        onDrop={(e) => { e.preventDefault(); setOver(false); void upload([...e.dataTransfer.files].slice(0, multiple ? undefined : 1)); }}
        className={cn("flex flex-col items-center gap-3 rounded-card border border-dashed bg-canvas px-4 py-6 text-center transition-colors", over && "border-brand bg-tint")}
      >
        <Button variant="outline" onClick={() => input.current?.click()}><Upload />{t("upload")}</Button>
        <p className="text-sm text-muted"><span className="max-md:hidden">{t("dropHere")}. </span>{t("uploadHint")}</p>
        <input
          ref={input} type="file" hidden multiple={multiple} accept={types.join(",")} data-testid="file-input"
          onChange={(e) => { const files = [...(e.target.files ?? [])]; e.target.value = ""; void upload(files); }}
        />
      </div>
      {uploads.length > 0 && (
        <ul className="mt-3 space-y-2" aria-live="polite">
          {uploads.map((u) => (
            <li key={u.key} className="rounded-control border bg-surface px-3 py-2.5 text-sm">
              <div className="flex items-center gap-3">
                <bdi className="min-w-0 flex-1 truncate">{u.name}</bdi>
                {u.error ? (
                  <button type="button" aria-label={t("close")} onClick={() => dismiss(u.key)} className="-m-1 p-2 text-muted"><X className="size-4" /></button>
                ) : (
                  <span className="text-muted tabular-nums">{u.progress}%</span>
                )}
              </div>
              {u.error ? <p className="text-danger">{t(`err_${u.error}`)}</p> : (
                <div role="progressbar" aria-label={`${t("uploading")} ${u.name}`} aria-valuenow={u.progress} aria-valuemin={0} aria-valuemax={100} className="mt-2 h-1.5 overflow-hidden rounded-full bg-ink/8">
                  <div className="h-full rounded-full bg-brand transition-[width]" style={{ width: `${u.progress}%` }} />
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

export function Thumb({ url, mime, alt = "", sizes = "180px", contain }: { url: string; mime: string; alt?: string; sizes?: string; contain?: boolean }) {
  if (!mime.startsWith("image/")) return <span className="grid size-full place-items-center bg-tint text-brand"><FileText className="size-8" /></span>;
  // Icons and animations are not worth re-encoding for a thumbnail.
  return <Image src={url} alt={alt} fill sizes={sizes} unoptimized={/icon|gif/.test(mime)} className={contain ? "object-contain" : "object-cover"} />;
}

const toRef = (m: MediaItem): MediaRef => ({ id: m.id, url: m.url, name: m.name, mime: m.mime });

function PickerBody({ kind, folder, multiple, onPick }: { kind: MediaKind; folder: Folder; multiple?: boolean; onPick: (files: MediaRef[]) => void }) {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  const [items, setItems] = useState<MediaItem[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [q, setQ] = useState("");
  const [picked, setPicked] = useState<MediaRef[]>([]);

  const load = useCallback(async (search: string, next: number) => {
    const result = await run(() => listMedia({ q: search, kind, page: next }));
    if (!result.ok) return;
    setItems((old) => (next === 1 ? result.data.items : [...old, ...result.data.items.filter((i) => !old.some((o) => o.id === i.id))]));
    setTotal(result.data.total);
    setPage(next);
  }, [run, kind]);

  useEffect(() => {
    const timer = setTimeout(() => void load(q, 1), q ? 300 : 0);
    return () => clearTimeout(timer);
  }, [q, load]);

  const toggle = (m: MediaRef) => {
    if (!multiple) return onPick([m]);
    setPicked((all) => (all.some((p) => p.id === m.id) ? all.filter((p) => p.id !== m.id) : [...all, m]));
  };
  const added = useCallback((item: MediaItem) => {
    setItems((all) => [item, ...all]);
    setTotal((n) => n + 1);
    if (multiple) setPicked((all) => [...all, toRef(item)]);
    else onPick([toRef(item)]);
  }, [multiple, onPick]);

  return (
    <>
      <div className="flex-1 space-y-4 overflow-y-auto p-5">
        <Dropzone folder={folder} kind={kind} multiple={multiple} onUploaded={added} />
        <div className="relative">
          <Search aria-hidden className="absolute inset-s-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
          <Input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t("search")} aria-label={t("search")} className="ps-10" />
        </div>
        {items.length === 0 && !pending && <p className="py-10 text-center text-muted">{q ? t("noMatches") : t("noMedia")}</p>}
        <ul className="grid grid-cols-3 gap-3 sm:grid-cols-4">
          {items.map((m) => {
            const selected = picked.some((p) => p.id === m.id);
            return (
              <li key={m.id}>
                <button type="button" aria-pressed={multiple ? selected : undefined} onClick={() => toggle(toRef(m))} className="group block w-full text-start">
                  <span className={cn("relative block aspect-square overflow-hidden rounded-control border bg-ink/5 group-hover:border-brand", selected && "ring-2 ring-brand ring-offset-2")}>
                    <Thumb url={m.url} mime={m.mime} />
                    {selected && <span className="absolute inset-e-1.5 top-1.5 grid size-6 place-items-center rounded-full bg-brand text-white"><Check className="size-4" /></span>}
                  </span>
                  <bdi className="mt-1 block truncate text-xs text-muted">{m.name}</bdi>
                </button>
              </li>
            );
          })}
        </ul>
        {items.length < total && <Button variant="outline" className="w-full" disabled={pending} onClick={() => void load(q, page + 1)}>{t("loadMore")}</Button>}
      </div>
      {multiple && (
        <div className="border-t p-4 pb-[max(1rem,env(safe-area-inset-bottom))]">
          <Button className="w-full" disabled={!picked.length} onClick={() => onPick(picked)}>{t("useSelected", { n: picked.length })}</Button>
        </div>
      )}
    </>
  );
}

export function MediaPicker({ open, onOpenChange, onPick, ...rest }: {
  open: boolean; onOpenChange: (open: boolean) => void; kind: MediaKind; folder: Folder; multiple?: boolean; onPick: (files: MediaRef[]) => void;
}) {
  const { t } = useAdminI18n();
  const pick = useCallback((files: MediaRef[]) => { onPick(files); onOpenChange(false); }, [onPick, onOpenChange]);
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent layout="panel" title={t("chooseMedia")} closeLabel={t("close")}><PickerBody {...rest} onPick={pick} /></DialogContent>
    </Dialog>
  );
}
