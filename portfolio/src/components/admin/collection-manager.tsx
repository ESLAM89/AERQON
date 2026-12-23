"use client";
import { ArrowDown, ArrowUp, Pencil, Plus, Trash2 } from "lucide-react";
import { useState } from "react";
import type { FieldValues } from "react-hook-form";
import type { z } from "zod";
import { Badge, type Tone } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent } from "@/components/ui/dialog";
import { Switch } from "@/components/ui/switch";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import type { ActionResult } from "@/lib/auth/action";
import { reorder, setFlag } from "@/services/admin/content";
import { ConfirmDialog, EmptyState, PageTitle } from "./bits";
import { EntityForm, type FieldGroup } from "./entity-form";

export type CollectionItem = {
  id: string; title: string; subtitle?: string; badges?: { text: string; tone?: Tone }[]; group?: string;
  visual: React.ReactNode; active: boolean; values: FieldValues;
};

/** List, order, show/hide, edit and delete for every simple content type. */
export function CollectionManager({ table, flag, items, text, schema, blank, groups, save, remove, deleteDialog }: {
  table: "categories" | "services" | "skills" | "testimonials";
  flag: "is_active" | "is_visible";
  items: CollectionItem[];
  text: { title: string; create: string; edit: string; empty: string };
  schema: z.ZodType;
  blank: FieldValues;
  groups: FieldGroup[];
  save: (values: unknown) => Promise<ActionResult<unknown>>;
  remove: (id: string) => Promise<ActionResult<unknown>>;
  /** Replaces the plain confirmation when deleting needs more than a yes. */
  deleteDialog?: (item: CollectionItem, close: () => void) => React.ReactNode;
}) {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  const [editing, setEditing] = useState<CollectionItem | "new" | null>(null);
  const [deleting, setDeleting] = useState<CollectionItem | null>(null);

  const move = (item: CollectionItem, step: -1 | 1) => {
    // Neighbours are those in the same group, so an arrow always has a visible effect.
    const peers = items.filter((i) => i.group === item.group);
    const other = peers[peers.indexOf(item) + step];
    const ids = items.map((i) => (i === item ? other.id : i === other ? item.id : i.id));
    void run(() => reorder(table, ids));
  };
  const sections = [...new Set(items.map((i) => i.group))];

  return (
    <>
      <PageTitle title={text.title}><Button onClick={() => setEditing("new")}><Plus />{text.create}</Button></PageTitle>
      {items.length === 0 && <EmptyState>{text.empty}</EmptyState>}
      <div className="space-y-6">
        {sections.map((section) => {
          const rows = items.filter((i) => i.group === section);
          return (
            <section key={section ?? ""}>
              {section && <h2 className="mb-2 text-sm font-medium text-muted">{section}</h2>}
              <ul className="divide-y rounded-card border bg-surface">
                {rows.map((item, i) => (
                  <li key={item.id} className="flex flex-wrap items-center gap-x-4 gap-y-2 p-3 sm:flex-nowrap sm:px-4">
                    <span className="grid size-11 shrink-0 place-items-center overflow-hidden rounded-control bg-tint text-brand">{item.visual}</span>
                    <button type="button" onClick={() => setEditing(item)} className="min-w-0 flex-1 rounded-control text-start">
                      <span className="flex flex-wrap items-center gap-2 font-medium"><bdi>{item.title}</bdi>{item.badges?.map((b) => <Badge key={b.text} tone={b.tone}>{b.text}</Badge>)}</span>
                      {item.subtitle && <span className="mt-0.5 line-clamp-1 text-sm text-muted"><bdi>{item.subtitle}</bdi></span>}
                    </button>
                    <span className="flex items-center gap-0.5 max-sm:w-full max-sm:justify-end">
                      <Switch checked={item.active} disabled={pending} aria-label={`${t("shown")}: ${item.title}`} onCheckedChange={(v) => void run(() => setFlag(table, flag, item.id, v), t(v ? "shown" : "hidden"))} className="me-2" />
                      <Button variant="ghost" size="icon-sm" aria-label={`${t("moveUp")}: ${item.title}`} disabled={pending || i === 0} onClick={() => move(item, -1)}><ArrowUp /></Button>
                      <Button variant="ghost" size="icon-sm" aria-label={`${t("moveDown")}: ${item.title}`} disabled={pending || i === rows.length - 1} onClick={() => move(item, 1)}><ArrowDown /></Button>
                      <Button variant="ghost" size="icon-sm" aria-label={`${t("edit")}: ${item.title}`} onClick={() => setEditing(item)}><Pencil /></Button>
                      <Button variant="ghost" size="icon-sm" aria-label={`${t("delete")}: ${item.title}`} className="text-danger" onClick={() => setDeleting(item)}><Trash2 /></Button>
                    </span>
                  </li>
                ))}
              </ul>
            </section>
          );
        })}
      </div>

      <Dialog open={editing !== null} onOpenChange={(open) => !open && setEditing(null)}>
        {editing && (
          <DialogContent layout="panel" title={editing === "new" ? text.create : text.edit} closeLabel={t("close")}>
            <EntityForm key={editing === "new" ? "new" : editing.id} inPanel schema={schema} defaults={editing === "new" ? blank : editing.values} groups={groups} submit={save} onSaved={() => setEditing(null)} />
          </DialogContent>
        )}
      </Dialog>

      {deleting && (deleteDialog?.(deleting, () => setDeleting(null)) ?? (
        <ConfirmDialog
          open onOpenChange={() => setDeleting(null)} pending={pending} title={t("deleteItem", { name: deleting.title })} text={t("cannotUndo")} confirmLabel={t("delete")}
          onConfirm={async () => { if ((await run(() => remove(deleting.id), t("deleted"))).ok) setDeleting(null); }}
        />
      ))}
    </>
  );
}
