"use client";
import { zodResolver } from "@hookform/resolvers/zod";
import { useEffect, useState } from "react";
import { FormProvider, useForm, type DefaultValues, type FieldErrors, type FieldValues, type Resolver } from "react-hook-form";
import { toast } from "sonner";
import type { z } from "zod";
import { Button } from "@/components/ui/button";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import type { Locale } from "@/i18n/config";
import type { ActionResult } from "@/lib/auth/action";
import { cn } from "@/lib/utils";
import { Field, type FieldDef } from "./fields";

export type FieldGroup = { title?: string; hint?: string; fields: FieldDef[] };

/** Dotted paths of every field that has an error. */
function errorPaths(errors: FieldErrors, prefix = ""): string[] {
  return Object.entries(errors).flatMap(([key, value]) => {
    if (!value || typeof value !== "object" || key === "ref") return [];
    const path = prefix ? `${prefix}.${key}` : key;
    return "message" in value && typeof value.message === "string" ? [path] : errorPaths(value as FieldErrors, path);
  });
}

/**
 * Builds a validated, bilingual form from a list of fields. Localized fields show one
 * language at a time, which keeps long editors usable on a phone.
 */
export function EntityForm({ schema, defaults, groups, aside, localizedUnder = "translations", submit, onSaved, savedMessage, inPanel, extraActions }: {
  schema: z.ZodType;
  defaults: FieldValues;
  groups: FieldGroup[];
  aside?: FieldGroup[];
  localizedUnder?: string;
  submit: (values: unknown) => Promise<ActionResult<unknown>>;
  onSaved?: (data: unknown) => void;
  savedMessage?: string;
  inPanel?: boolean;
  extraActions?: React.ReactNode;
}) {
  const { t, locale } = useAdminI18n();
  const { run, pending } = useAction();
  const [lang, setLang] = useState<Locale>(locale);
  const form = useForm({
    resolver: zodResolver(schema as never) as unknown as Resolver<FieldValues>,
    defaultValues: defaults as DefaultValues<FieldValues>,
  });
  const { isDirty, errors } = form.formState;
  const localized = [...groups, ...(aside ?? [])].some((g) => g.fields.some((f) => f.localized));
  const paths = errorPaths(errors);
  const errorsIn = (l: Locale) => paths.filter((p) => p.startsWith(`${localizedUnder}.${l}.`)).length;

  useEffect(() => {
    if (!isDirty) return;
    const warn = (e: BeforeUnloadEvent) => e.preventDefault();
    window.addEventListener("beforeunload", warn);
    return () => window.removeEventListener("beforeunload", warn);
  }, [isDirty]);

  const onSubmit = form.handleSubmit(
    async (values) => {
      const result = await run(() => submit(values), savedMessage ?? t("saved"));
      if (!result.ok) {
        if (result.error === "slugTaken") form.setError("slug", { message: "err_slugTaken" }, { shouldFocus: true });
        return;
      }
      form.reset(form.getValues());
      onSaved?.(result.data);
    },
    (invalid) => {
      toast.error(t("fixErrors"));
      const found = errorPaths(invalid);
      // Open the language that holds the problem, unless the current one already does.
      const inLang = (l: Locale) => found.some((p) => p.startsWith(`${localizedUnder}.${l}.`));
      const other: Locale = lang === "en" ? "ar" : "en";
      if (!inLang(lang) && inLang(other)) setLang(other);
      requestAnimationFrame(() => requestAnimationFrame(() => document.querySelector("form [aria-invalid=true]")?.scrollIntoView({ block: "center" })));
    },
  );

  const render = (group: FieldGroup, i: number) => (
    <fieldset key={i} className={cn("min-w-0", !inPanel && "rounded-card border bg-surface p-5 sm:p-6")}>
      {group.title && <legend className="float-start mb-5 w-full text-base font-semibold">{group.title}{group.hint && <span className="mt-1 block text-sm font-normal text-muted">{group.hint}</span>}</legend>}
      <div className="clear-both space-y-5">
        {group.fields.map((f) =>
          f.localized
            ? (["en", "ar"] as const).map((l) => (
                // Both languages stay mounted, so switching never loses input.
                <div key={`${l}.${f.name}`} hidden={l !== lang}>
                  <Field def={f} name={`${localizedUnder}.${l}.${f.name}`} lang={l} />
                </div>
              ))
            : <Field key={f.name} def={f} name={f.name} />,
        )}
      </div>
    </fieldset>
  );

  return (
    <FormProvider {...form}>
      <form
        onSubmit={(e) => { e.stopPropagation(); void onSubmit(e); }}
        noValidate
        className={cn("flex flex-col", inPanel && "min-h-0 flex-1")}
      >
        {localized && (
          <div className={cn("z-20 flex items-center gap-3 border-b py-2.5", inPanel ? "bg-surface px-5" : "sticky top-16 -mx-4 mb-5 bg-canvas px-4 sm:-mx-6 sm:px-6 lg:-mx-8 lg:px-8")}>
            <div role="group" aria-label={t("editingLanguage")} className="grid flex-1 grid-cols-2 rounded-control bg-ink/7 p-1 sm:max-w-xs">
              {(["en", "ar"] as const).map((l) => (
                <button key={l} type="button" aria-pressed={lang === l} onClick={() => setLang(l)} className="flex h-9 items-center justify-center gap-2 rounded-lg text-sm font-medium text-muted aria-pressed:bg-surface aria-pressed:text-ink aria-pressed:shadow-sm">
                  {t(l === "en" ? "english" : "arabic")}
                  {errorsIn(l) > 0 && <span className="grid size-5 place-items-center rounded-full bg-danger text-xs text-white">{errorsIn(l)}</span>}
                </button>
              ))}
            </div>
            {isDirty && <span className="text-sm text-muted max-sm:hidden">{t("unsaved")}</span>}
          </div>
        )}
        <div className={cn(inPanel && "flex-1 space-y-5 overflow-y-auto p-5", !inPanel && "grid items-start gap-5", !inPanel && aside && "xl:grid-cols-[1fr_21rem]")}>
          <div className="min-w-0 space-y-5">{groups.map(render)}</div>
          {aside && <div className="min-w-0 space-y-5">{aside.map(render)}</div>}
        </div>
        <div className={cn("z-20 flex flex-wrap items-center gap-2 border-t p-4", inPanel ? "bg-surface pb-[max(1rem,env(safe-area-inset-bottom))]" : "sticky bottom-[calc(4rem+env(safe-area-inset-bottom))] -mx-4 mt-6 bg-canvas sm:-mx-6 sm:px-6 lg:bottom-0 lg:-mx-8 lg:px-8")}>
          <Button type="submit" disabled={pending} className="max-sm:flex-1">{pending ? t("saving") : t("save")}</Button>
          {extraActions}
        </div>
      </form>
    </FormProvider>
  );
}
