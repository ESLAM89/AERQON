"use client";
import { Archive, ArrowDown, ArrowUp, Copy, Ellipsis, Eye, EyeOff, Globe, Pencil, Plus, RotateCcw, Search, Send, Star, Trash2 } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { DropdownMenu as M } from "radix-ui";
import { useState } from "react";
import { ProjectCover } from "@/components/public/project-cover";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input, Select } from "@/components/ui/input";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import type { AdminKey } from "@/i18n/admin";
import { cn } from "@/lib/utils";
import { deleteProject, duplicateProject, reorder, setFlag, setPublication } from "@/services/admin/content";
import { ConfirmDialog, EmptyState, LocalTime, PageTitle } from "./bits";

type Publication = "draft" | "published" | "archived";
export type AdminProject = {
  id: string; slug: string; title: string; category: string | null; status: AdminKey; publication: Publication;
  featured: boolean; updatedAt: string; cover: { url: string; width: number | null; height: number | null; mime: string } | null;
};
export const publicationTone = { draft: "neutral", published: "success", archived: "warning" } as const;

export function ProjectList({ projects, initialFilter }: { projects: AdminProject[]; initialFilter: string }) {
  const { t, locale } = useAdminI18n();
  const { run, pending } = useAction();
  const router = useRouter();
  const [q, setQ] = useState("");
  const [state, setState] = useState(initialFilter);
  const [deleting, setDeleting] = useState<AdminProject | null>(null);
  const [deleteFiles, setDeleteFiles] = useState(false);

  const filtered = Boolean(q.trim() || state);
  const shown = projects.filter((p) => (!state || p.publication === state) && `${p.title} ${p.slug} ${p.category ?? ""}`.toLowerCase().includes(q.trim().toLowerCase()));
  const move = (index: number, step: number) => {
    const ids = projects.map((p) => p.id);
    [ids[index], ids[index + step]] = [ids[index + step], ids[index]];
    void run(() => reorder("projects", ids));
  };
  const item = "flex h-11 w-full cursor-pointer items-center gap-3 rounded-lg px-3 text-sm outline-none data-highlighted:bg-ink/6 sm:h-10 [&_svg]:size-4 [&_svg]:text-muted";

  return (
    <>
      <PageTitle title={t("projects")}><Button asChild><Link href="/admin/projects/new"><Plus />{t("newProject")}</Link></Button></PageTitle>
      <div className="mb-4 grid gap-3 sm:grid-cols-[1fr_12rem]">
        <div className="relative">
          <Search aria-hidden className="absolute inset-s-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
          <Input type="search" value={q} onChange={(e) => setQ(e.target.value)} aria-label={t("search")} placeholder={t("search")} className="ps-10" />
        </div>
        <Select value={state} onChange={(e) => setState(e.target.value)} aria-label={t("publicationStatus")}>
          <option value="">{t("all")}</option>
          <option value="published">{t("published")}</option><option value="draft">{t("drafts")}</option><option value="archived">{t("archived")}</option>
        </Select>
      </div>
      {filtered && shown.length > 1 && <p className="mb-3 text-sm text-muted">{t("reorderHint")}</p>}
      {shown.length === 0 ? <EmptyState>{t(filtered ? "noMatches" : "noProjects")}</EmptyState> : (
        <ul className="divide-y rounded-card border bg-surface">
          {shown.map((p) => {
            const index = projects.indexOf(p);
            return (
              <li key={p.id} data-slug={p.slug} className="flex items-center gap-3 p-3 sm:gap-4 sm:px-4">
                <ProjectCover cover={p.cover && { ...p.cover, alt: "" }} title="" slug={p.slug} sizes="96px" className="aspect-[4/3] w-20 shrink-0 rounded-control sm:w-24" />
                <div className="min-w-0 flex-1">
                  <Link href={`/admin/projects/${p.id}`} className="block truncate rounded font-medium hover:text-brand"><bdi>{p.title}</bdi></Link>
                  <p className="mt-1 flex flex-wrap items-center gap-1.5 text-sm text-muted">
                    <Badge tone={publicationTone[p.publication]}>{t(p.publication)}</Badge>
                    {p.featured && <Badge tone="brand"><Star className="size-3 fill-current" />{t("featured")}</Badge>}
                    <span className="max-md:hidden">{p.category}</span>
                  </p>
                  <p className="mt-1 text-xs text-muted">{t("updated")}: <LocalTime value={p.updatedAt} /></p>
                </div>
                {!filtered && (
                  <span className="flex max-sm:flex-col">
                    <Button variant="ghost" size="icon-sm" aria-label={`${t("moveUp")}: ${p.title}`} disabled={pending || index === 0} onClick={() => move(index, -1)}><ArrowUp /></Button>
                    <Button variant="ghost" size="icon-sm" aria-label={`${t("moveDown")}: ${p.title}`} disabled={pending || index === projects.length - 1} onClick={() => move(index, 1)}><ArrowDown /></Button>
                  </span>
                )}
                <M.Root dir={locale === "ar" ? "rtl" : "ltr"}>
                  <M.Trigger asChild><Button variant="ghost" size="icon" aria-label={`${t("actions")}: ${p.title}`}><Ellipsis /></Button></M.Trigger>
                  <M.Portal>
                    <M.Content align="end" collisionPadding={12} className="z-40 w-60 rounded-xl border bg-surface p-1.5 shadow-lift">
                      <M.Item className={item} onSelect={() => router.push(`/admin/projects/${p.id}`)}><Pencil />{t("edit")}</M.Item>
                      <M.Item asChild className={item}><a href={`/admin/preview/${p.id}`} target="_blank" rel="noopener"><Eye />{t("preview")}</a></M.Item>
                      {p.publication === "published" && <M.Item asChild className={item}><a href={`/${locale}/projects/${p.slug}`} target="_blank" rel="noopener"><Globe />{t("viewLive")}</a></M.Item>}
                      <M.Separator className="my-1.5 h-px bg-line" />
                      {p.publication !== "published" && <M.Item className={item} onSelect={() => void run(() => setPublication(p.id, "published"), t("publishedToast"))}><Send className="rtl:-scale-x-100" />{t("publish")}</M.Item>}
                      {p.publication === "published" && <M.Item className={item} onSelect={() => void run(() => setPublication(p.id, "draft"), t("unpublishedToast"))}><EyeOff />{t("unpublish")}</M.Item>}
                      {p.publication === "archived"
                        ? <M.Item className={item} onSelect={() => void run(() => setPublication(p.id, "draft"), t("unpublishedToast"))}><RotateCcw />{t("restore")}</M.Item>
                        : <M.Item className={item} onSelect={() => void run(() => setPublication(p.id, "archived"), t("archivedToast"))}><Archive />{t("archive")}</M.Item>}
                      <M.Item className={item} onSelect={() => void run(() => setFlag("projects", "is_featured", p.id, !p.featured), t("saved"))}><Star />{t(p.featured ? "unfeature" : "feature")}</M.Item>
                      <M.Item className={item} onSelect={async () => { const r = await run(() => duplicateProject(p.id), t("duplicated")); if (r.ok) router.push(`/admin/projects/${r.data.id}`); }}><Copy />{t("duplicate")}</M.Item>
                      <M.Separator className="my-1.5 h-px bg-line" />
                      <M.Item className={cn(item, "text-danger [&_svg]:text-danger")} onSelect={() => { setDeleteFiles(false); setDeleting(p); }}><Trash2 />{t("delete")}</M.Item>
                    </M.Content>
                  </M.Portal>
                </M.Root>
              </li>
            );
          })}
        </ul>
      )}
      <ConfirmDialog
        open={deleting !== null} onOpenChange={(o) => !o && setDeleting(null)} pending={pending} confirmLabel={t("delete")}
        title={t("deleteProject", { name: deleting?.title ?? "" })} text={t("deleteProjectText")}
        onConfirm={async () => { if (deleting && (await run(() => deleteProject(deleting.id, deleteFiles), t("deleted"))).ok) setDeleting(null); }}
      >
        <label className="flex items-start gap-3"><input type="checkbox" className="mt-0.5 size-5 accent-brand" checked={deleteFiles} onChange={(e) => setDeleteFiles(e.target.checked)} />{t("deleteFiles")}</label>
      </ConfirmDialog>
    </>
  );
}
