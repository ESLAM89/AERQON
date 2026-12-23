"use client";
import { ArrowDown, ArrowUp, ChevronLeft, ChevronRight, Plus, Star, Trash2 } from "lucide-react";
import { useEffect, useState } from "react";
import { Controller, useFieldArray, useFormContext, useWatch, type FieldError } from "react-hook-form";
import { Icon, icons } from "@/components/shared/icon";
import { Button } from "@/components/ui/button";
import { Input, Label, Select, Textarea } from "@/components/ui/input";
import { Switch } from "@/components/ui/switch";
import { useAdminI18n } from "@/hooks/use-admin";
import { fieldErrorKey } from "@/i18n/admin";
import { localeNames, locales, type Locale } from "@/i18n/config";
import type { Folder, MediaKind } from "@/lib/media";
import { contrast, slugify } from "@/lib/text";
import { cn } from "@/lib/utils";
import type { MediaRef } from "@/lib/validations/shared";
import { MediaPicker, Thumb } from "./media-picker";

type Base = { name: string; label: string; hint?: string; localized?: boolean; optional?: boolean };
export type FieldDef = Base &
  (
    | { type: "text" | "url" | "email" | "tel" | "lines" | "switch" | "icon" | "color" | "blocks" | "steps" | "challenges" | "gallery" | "languages"; ltr?: boolean }
    | { type: "textarea"; rows?: number }
    | { type: "slug"; from: string }
    | { type: "select"; options: { value: string; label: string }[] }
    | { type: "media"; kind: MediaKind; folder: Folder }
  );

type Control = { id: string; name: string; lang?: Locale; invalid: boolean; describedBy?: string };
const direction = (lang?: Locale) => (lang ? { lang, dir: lang === "ar" ? "rtl" : "ltr" } : {});

export function Field({ def, name, lang }: { def: FieldDef; name: string; lang?: Locale }) {
  const { t } = useAdminI18n();
  const { getFieldState, formState } = useFormContext();
  const error = getFieldState(name, formState).error as FieldError | undefined;
  const id = name.replaceAll(".", "-");
  // List fields may carry the message on one of their items or on `root`.
  const message = error && (error.message ?? (error.root as FieldError | undefined)?.message ?? "invalid");
  const c: Control = {
    id, name, lang, invalid: Boolean(error),
    describedBy: [def.hint && `${id}-hint`, error && `${id}-error`].filter(Boolean).join(" ") || undefined,
  };
  const hint = def.hint && <p id={`${id}-hint`} className="mt-1 text-sm text-muted">{def.hint}</p>;
  const problem = error && <p id={`${id}-error`} className="mt-1.5 text-sm text-danger">{t(fieldErrorKey(message))}</p>;

  if (def.type === "switch")
    return (
      <div className="flex items-start justify-between gap-4">
        <div><Label htmlFor={id}>{def.label}</Label>{hint}{problem}</div>
        <Controller name={name} render={({ field }) => <Switch id={id} checked={field.value} onCheckedChange={field.onChange} />} />
      </div>
    );

  const grouped = ["blocks", "steps", "challenges", "gallery", "icon", "media", "languages"].includes(def.type);
  const label = <>{def.label}{def.optional && <span className="font-normal text-muted"> ({t("optional")})</span>}</>;
  return (
    <div role={grouped ? "group" : undefined} aria-labelledby={grouped ? `${id}-label` : undefined}>
      {grouped ? <p id={`${id}-label`} className="text-sm font-medium">{label}</p> : <Label htmlFor={id}>{label}</Label>}
      {hint}
      <div className="mt-2"><ControlFor def={def} c={c} /></div>
      {problem}
    </div>
  );
}

function ControlFor({ def, c }: { def: FieldDef; c: Control }) {
  const { register } = useFormContext();
  const props = { id: c.id, "aria-invalid": c.invalid, "aria-describedby": c.describedBy };
  switch (def.type) {
    case "text":
      return <Input {...props} {...direction(c.lang)} {...(def.ltr && { dir: "ltr" })} {...register(c.name)} />;
    case "url":
    case "email":
    case "tel":
      return <Input {...props} type={def.type} dir="ltr" placeholder={def.type === "url" ? "https://" : undefined} {...register(c.name)} />;
    case "textarea":
      return <Textarea {...props} {...direction(c.lang)} rows={def.rows ?? 4} {...register(c.name)} />;
    case "select":
      return <Select {...props} {...register(c.name)}>{def.options.map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}</Select>;
    case "lines":
      return <Controller name={c.name} render={({ field }) => (
        <Textarea {...props} {...direction(c.lang)} ref={field.ref} onBlur={field.onBlur} rows={4} value={field.value.join("\n")} onChange={(e) => field.onChange(e.target.value === "" ? [] : e.target.value.split("\n"))} />
      )} />;
    case "slug":
      return <SlugControl c={c} from={def.from} />;
    case "icon":
      return <IconControl c={c} />;
    case "color":
      return <ColorControl c={c} />;
    case "languages":
      return <LanguagesControl c={c} />;
    case "media":
      return <MediaControl c={c} kind={def.kind} folder={def.folder} />;
    case "blocks":
      return <BlocksControl c={c} />;
    case "steps":
      return <PairsControl c={c} keys={["title", "text"]} labels={["title", "description"]} />;
    case "challenges":
      return <PairsControl c={c} keys={["challenge", "solution"]} labels={["challenge", "challengeSolution"]} />;
    case "gallery":
      return <GalleryControl c={c} />;
  }
}

/** Follows the source title until the owner edits it. Existing addresses never change on their own. */
function SlugControl({ c, from }: { c: Control; from: string }) {
  const { register, setValue, getValues } = useFormContext();
  const [auto, setAuto] = useState(() => !getValues(c.name));
  const source = useWatch({ name: from }) as string;
  useEffect(() => {
    if (auto && source !== undefined) setValue(c.name, slugify(source), { shouldDirty: Boolean(source) });
  }, [auto, source, setValue, c.name]);
  return <Input id={c.id} dir="ltr" autoCapitalize="none" spellCheck={false} aria-invalid={c.invalid} aria-describedby={c.describedBy} {...register(c.name, { onChange: (e) => setAuto(e.target.value === "") })} />;
}

function IconControl({ c }: { c: Control }) {
  return (
    <Controller name={c.name} render={({ field }) => (
      <div className="grid max-h-44 grid-cols-[repeat(auto-fill,minmax(2.75rem,1fr))] gap-1 overflow-y-auto rounded-control border p-1.5">
        {Object.keys(icons).map((name) => (
          <button key={name} type="button" title={name} aria-label={name} aria-pressed={field.value === name} onClick={() => field.onChange(name)} className="grid h-11 place-items-center rounded-lg text-muted hover:bg-ink/6 aria-pressed:bg-brand aria-pressed:text-white">
            <Icon name={name} className="size-5" />
          </button>
        ))}
      </div>
    )} />
  );
}

function ColorControl({ c }: { c: Control }) {
  const { t } = useAdminI18n();
  return (
    <Controller name={c.name} render={({ field }) => {
      const valid = /^#[0-9A-Fa-f]{6}$/.test(field.value);
      return (
        <>
          <div className="flex gap-2">
            <input type="color" aria-label={c.id} value={valid ? field.value : "#000000"} onChange={(e) => field.onChange(e.target.value.toUpperCase())} className="h-11 w-14 shrink-0 rounded-control border bg-surface p-1" />
            <Input id={c.id} dir="ltr" aria-invalid={c.invalid} aria-describedby={c.describedBy} value={field.value} onChange={field.onChange} onBlur={field.onBlur} />
          </div>
          {valid && c.name !== "accent_color" && contrast(field.value, "#ffffff") < 4.5 && <p className="mt-1.5 text-sm text-warning">{t("lowContrast")}</p>}
        </>
      );
    }} />
  );
}

function LanguagesControl({ c }: { c: Control }) {
  return (
    <Controller name={c.name} render={({ field }) => (
      <div className="flex flex-wrap gap-x-6">
        {locales.map((l) => (
          <label key={l} className="flex min-h-11 items-center gap-2.5">
            <input type="checkbox" className="size-5 accent-brand" checked={field.value.includes(l)} onChange={(e) => field.onChange(locales.filter((x) => (x === l ? e.target.checked : field.value.includes(x))))} />
            <span lang={l}>{localeNames[l]}</span>
          </label>
        ))}
      </div>
    )} />
  );
}

function MediaControl({ c, kind, folder }: { c: Control; kind: MediaKind; folder: Folder }) {
  const { t } = useAdminI18n();
  const [open, setOpen] = useState(false);
  return (
    <Controller name={c.name} render={({ field }) => {
      const value = field.value as MediaRef | null;
      return (
        <div className="flex items-center gap-4">
          {value && (
            <span className="relative block size-20 shrink-0 overflow-hidden rounded-control border bg-ink/5"><Thumb url={value.url} mime={value.mime} contain /></span>
          )}
          <div className="min-w-0">
            {value && <bdi className="mb-2 block truncate text-sm text-muted">{value.name}</bdi>}
            <div className="flex flex-wrap gap-2">
              <Button variant="outline" size="sm" onClick={() => setOpen(true)}>{t(value ? "replace" : "chooseFile")}</Button>
              {value && <Button variant="ghost" size="sm" onClick={() => field.onChange(null)}>{t("remove")}</Button>}
            </div>
          </div>
          <MediaPicker open={open} onOpenChange={setOpen} kind={kind} folder={folder} onPick={([file]) => field.onChange(file)} />
        </div>
      );
    }} />
  );
}

function RowTools({ index, count, move, remove, sideways }: { index: number; count: number; move: (from: number, to: number) => void; remove: (i: number) => void; sideways?: boolean }) {
  const { t } = useAdminI18n();
  const [Back, Forward] = sideways ? [ChevronLeft, ChevronRight] : [ArrowUp, ArrowDown];
  return (
    <span className="flex">
      <Button variant="ghost" size="icon-sm" aria-label={t(sideways ? "moveEarlier" : "moveUp")} disabled={index === 0} onClick={() => move(index, index - 1)}><Back className={cn(sideways && "rtl:rotate-180")} /></Button>
      <Button variant="ghost" size="icon-sm" aria-label={t(sideways ? "moveLater" : "moveDown")} disabled={index === count - 1} onClick={() => move(index, index + 1)}><Forward className={cn(sideways && "rtl:rotate-180")} /></Button>
      <Button variant="ghost" size="icon-sm" aria-label={t("remove")} className="text-danger" onClick={() => remove(index)}><Trash2 /></Button>
    </span>
  );
}

function BlocksControl({ c }: { c: Control }) {
  const { t } = useAdminI18n();
  const { register } = useFormContext();
  const { fields, append, move, remove } = useFieldArray({ name: c.name });
  return (
    <div className="space-y-3">
      {fields.map((row, i) => (
        <div key={row.id} className="rounded-control border bg-canvas p-3">
          <div className="mb-2 flex items-center justify-between gap-2">
            <div className="w-36">
              <Select aria-label={t("blockType")} className="h-9" {...register(`${c.name}.${i}.type`)}>
                <option value="paragraph">{t("blockParagraph")}</option>
                <option value="heading">{t("blockHeading")}</option>
                <option value="list">{t("blockList")}</option>
                <option value="quote">{t("blockQuote")}</option>
              </Select>
            </div>
            <RowTools index={i} count={fields.length} move={move} remove={remove} />
          </div>
          <Textarea {...direction(c.lang)} aria-label={`${t("fullDescription")} ${i + 1}`} rows={3} className="field-sizing-content" {...register(`${c.name}.${i}.text`)} />
        </div>
      ))}
      <Button variant="outline" size="sm" onClick={() => append({ type: "paragraph", text: "" })}><Plus />{t("addBlock")}</Button>
    </div>
  );
}

function PairsControl({ c, keys, labels }: { c: Control; keys: [string, string]; labels: ["title" | "challenge", "description" | "challengeSolution"] }) {
  const { t } = useAdminI18n();
  const { register } = useFormContext();
  const { fields, append, move, remove } = useFieldArray({ name: c.name });
  return (
    <div className="space-y-3">
      {fields.map((row, i) => (
        <div key={row.id} className="rounded-control border bg-canvas p-3">
          <div className="mb-1 flex items-center justify-between"><span className="text-sm text-muted tabular-nums">{i + 1}</span><RowTools index={i} count={fields.length} move={move} remove={remove} /></div>
          <div className="space-y-2">
            <Input {...direction(c.lang)} aria-label={`${t(labels[0])} ${i + 1}`} placeholder={t(labels[0])} {...register(`${c.name}.${i}.${keys[0]}`)} />
            <Textarea {...direction(c.lang)} rows={2} className="min-h-18" aria-label={`${t(labels[1])} ${i + 1}`} placeholder={t(labels[1])} {...register(`${c.name}.${i}.${keys[1]}`)} />
          </div>
        </div>
      ))}
      <Button variant="outline" size="sm" onClick={() => append({ [keys[0]]: "", [keys[1]]: "" })}><Plus />{t("add")}</Button>
    </div>
  );
}

type GalleryRow = { media: MediaRef; is_cover: boolean; alt_en: string; alt_ar: string };

function GalleryControl({ c }: { c: Control }) {
  const { t } = useAdminI18n();
  const [open, setOpen] = useState(false);
  return (
    <Controller name={c.name} render={({ field }) => {
      const rows = field.value as GalleryRow[];
      const set = field.onChange as (next: GalleryRow[]) => void;
      const withCover = (list: GalleryRow[]) => (list.length && !list.some((r) => r.is_cover) ? list.map((r, i) => ({ ...r, is_cover: i === 0 })) : list);
      const move = (from: number, to: number) => { const next = [...rows]; next.splice(to, 0, ...next.splice(from, 1)); set(next); };
      const patch = (i: number, p: Partial<GalleryRow>) => set(rows.map((r, j) => (j === i ? { ...r, ...p } : r)));
      return (
        <>
          {rows.length === 0 && <p className="mb-3 text-sm text-muted">{t("noImages")}</p>}
          <ul className="mb-3 grid gap-3 sm:grid-cols-2">
            {rows.map((row, i) => (
              <li key={row.media.id} className={cn("overflow-hidden rounded-control border bg-canvas", row.is_cover && "border-brand")}>
                <div className="relative aspect-[16/10] bg-ink/5">
                  <Thumb url={row.media.url} mime={row.media.mime} sizes="400px" />
                  <button type="button" aria-pressed={row.is_cover} onClick={() => set(rows.map((r, j) => ({ ...r, is_cover: j === i })))} className="absolute inset-s-2 top-2 inline-flex h-9 items-center gap-1.5 rounded-lg bg-white/95 px-3 text-xs font-medium text-ink shadow aria-pressed:bg-brand aria-pressed:text-white">
                    <Star className={cn("size-3.5", row.is_cover && "fill-current")} />{t(row.is_cover ? "cover" : "makeCover")}
                  </button>
                </div>
                <div className="space-y-2 p-3">
                  <div className="flex items-center justify-between gap-2">
                    <bdi className="truncate text-xs text-muted">{row.media.name}</bdi>
                    <RowTools sideways index={i} count={rows.length} move={move} remove={(x) => set(withCover(rows.filter((_, j) => j !== x)))} />
                  </div>
                  <Input lang="en" dir="ltr" value={row.alt_en} maxLength={200} onChange={(e) => patch(i, { alt_en: e.target.value })} aria-label={`${t("altText")} (${t("english")})`} placeholder={`${t("altText")} (${t("english")})`} />
                  <Input lang="ar" dir="rtl" value={row.alt_ar} maxLength={200} onChange={(e) => patch(i, { alt_ar: e.target.value })} aria-label={`${t("altText")} (${t("arabic")})`} placeholder={`${t("altText")} (${t("arabic")})`} />
                </div>
              </li>
            ))}
          </ul>
          <Button variant="outline" size="sm" onClick={() => setOpen(true)}><Plus />{t("addImages")}</Button>
          <MediaPicker open={open} onOpenChange={setOpen} kind="image" folder="projects" multiple onPick={(files) =>
            set(withCover([...rows, ...files.filter((f) => !rows.some((r) => r.media.id === f.id)).map((media) => ({ media, is_cover: false, alt_en: "", alt_ar: "" }))]))
          } />
        </>
      );
    }} />
  );
}
