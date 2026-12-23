"use client";
import Image from "next/image";
import { useState } from "react";
import type { FieldValues } from "react-hook-form";
import { Icon } from "@/components/shared/icon";
import { Label, Select } from "@/components/ui/input";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import { categorySchema, serviceSchema, skillCategories, skillSchema, testimonialSchema } from "@/lib/validations/content";
import type { MediaRef } from "@/lib/validations/shared";
import { deleteCategory, deleteItem, saveCategory, saveService, saveSkill, saveTestimonial } from "@/services/admin/content";
import { ConfirmDialog } from "./bits";
import { CollectionManager, type CollectionItem } from "./collection-manager";

const bilingual = (fields: object) => ({ en: { ...fields }, ar: { ...fields } });
/** The name in the dashboard's language, or the other one while a translation is missing. */
const pick = (tr: Record<"en" | "ar", Record<string, unknown>>, locale: "en" | "ar", key: string) =>
  String(tr[locale][key] || tr[locale === "en" ? "ar" : "en"][key] || "");
const logo = (m: MediaRef | null, icon: string) =>
  m ? <Image src={m.url} alt="" width={44} height={44} className="size-full object-cover" /> : <Icon name={icon} className="size-5" />;

type Row = FieldValues & { id: string };

export function CategoriesManager({ rows }: { rows: { values: Row; projects: number }[] }) {
  const { t, locale } = useAdminI18n();
  const { run, pending } = useAction();
  const [target, setTarget] = useState("");
  const items = rows.map(({ values, projects }): CollectionItem => ({
    id: values.id, title: pick(values.translations, locale, "name"), subtitle: pick(values.translations, locale, "description"),
    badges: projects ? [{ text: t("projectsCount", { n: projects }) }] : [], visual: <Icon name={values.icon} className="size-5" />, active: values.is_active, values,
  }));
  return (
    <CollectionManager
      table="categories" flag="is_active" items={items} schema={categorySchema} save={saveCategory} remove={(id) => deleteCategory(id)}
      text={{ title: t("categories"), create: t("newCategory"), edit: t("editCategory"), empty: t("noCategories") }}
      blank={{ slug: "", icon: "folder", is_active: true, translations: bilingual({ name: "", description: "" }) }}
      groups={[{ fields: [
        { type: "text", name: "name", label: t("name"), localized: true },
        { type: "textarea", name: "description", label: t("description"), localized: true, optional: true, rows: 3 },
        { type: "slug", name: "slug", label: t("slug"), hint: t("slugHint"), from: "translations.en.name" },
        { type: "icon", name: "icon", label: t("icon") },
        { type: "switch", name: "is_active", label: t("shown") },
      ] }]}
      deleteDialog={(item, close) => {
        const count = rows.find((r) => r.values.id === item.id)?.projects ?? 0;
        if (!count) return undefined;
        const others = items.filter((i) => i.id !== item.id);
        const done = () => { setTarget(""); close(); };
        return (
          <ConfirmDialog
            open onOpenChange={done} pending={pending} disabled={!target} title={t("deleteItem", { name: item.title })}
            text={others.length ? t("categoryInUse", { n: count }) : t("needOtherCategory")} confirmLabel={t("moveAndDelete")}
            onConfirm={async () => { if ((await run(() => deleteCategory(item.id, target), t("deleted"))).ok) done(); }}
          >
            {others.length > 0 && (
              <><Label htmlFor="move-to" className="mb-2">{t("moveTo")}</Label>
                <Select id="move-to" value={target} onChange={(e) => setTarget(e.target.value)}>
                  <option value="" disabled>{t("choose")}</option>
                  {others.map((o) => <option key={o.id} value={o.id}>{o.title}</option>)}
                </Select></>
            )}
          </ConfirmDialog>
        );
      }}
    />
  );
}

export function ServicesManager({ rows }: { rows: Row[] }) {
  const { t, locale } = useAdminI18n();
  return (
    <CollectionManager
      table="services" flag="is_active" schema={serviceSchema} save={saveService} remove={(id) => deleteItem("services", id)}
      items={rows.map((v) => ({ id: v.id, title: pick(v.translations, locale, "title"), subtitle: pick(v.translations, locale, "description"), visual: <Icon name={v.icon} className="size-5" />, active: v.is_active, values: v }))}
      text={{ title: t("services"), create: t("newService"), edit: t("editService"), empty: t("noServices") }}
      blank={{ slug: "", icon: "code", is_active: true, translations: bilingual({ title: "", description: "", features: [], target_clients: "", cta_label: "" }) }}
      groups={[{ fields: [
        { type: "text", name: "title", label: t("title"), localized: true },
        { type: "textarea", name: "description", label: t("description"), localized: true },
        { type: "lines", name: "features", label: t("serviceFeatures"), hint: t("onePerLine"), localized: true, optional: true },
        { type: "text", name: "target_clients", label: t("targetClients"), localized: true, optional: true },
        { type: "text", name: "cta_label", label: t("ctaLabel"), hint: t("ctaHint"), localized: true, optional: true },
        { type: "slug", name: "slug", label: t("slug"), hint: t("slugHint"), from: "translations.en.title" },
        { type: "icon", name: "icon", label: t("icon") },
        { type: "switch", name: "is_active", label: t("shown") },
      ] }]}
    />
  );
}

export function SkillsManager({ rows }: { rows: Row[] }) {
  const { t } = useAdminI18n();
  const items = skillCategories.flatMap((category) => rows.filter((r) => r.category === category)).map((v): CollectionItem => ({
    id: v.id, title: v.name, subtitle: v.name_ar, group: t(v.category as (typeof skillCategories)[number]), visual: logo(v.logo, v.icon), active: v.is_visible, values: v,
  }));
  return (
    <CollectionManager
      table="skills" flag="is_visible" items={items} schema={skillSchema} save={saveSkill} remove={(id) => deleteItem("skills", id)}
      text={{ title: t("skills"), create: t("newSkill"), edit: t("editSkill"), empty: t("noSkills") }}
      blank={{ name: "", name_ar: "", icon: "code", logo: null, category: "mobile", is_visible: true }}
      groups={[{ fields: [
        { type: "text", name: "name", label: t("name"), ltr: true },
        { type: "text", name: "name_ar", label: t("nameAr"), hint: t("nameArHint"), optional: true },
        { type: "select", name: "category", label: t("category"), options: skillCategories.map((value) => ({ value, label: t(value) })) },
        { type: "icon", name: "icon", label: t("icon") },
        { type: "media", name: "logo", label: t("logo"), hint: t("logoHint"), optional: true, kind: "image", folder: "brand" },
        { type: "switch", name: "is_visible", label: t("shown") },
      ] }]}
    />
  );
}

export function TestimonialsManager({ rows }: { rows: Row[] }) {
  const { t, locale } = useAdminI18n();
  return (
    <CollectionManager
      table="testimonials" flag="is_visible" schema={testimonialSchema} save={saveTestimonial} remove={(id) => deleteItem("testimonials", id)}
      items={rows.map((v) => ({
        id: v.id, title: pick(v.translations, locale, "client_name"), subtitle: pick(v.translations, locale, "content"), badges: v.is_featured ? [{ text: t("featured"), tone: "brand" as const }] : [],
        visual: logo(v.image, "users"), active: v.is_visible, values: v,
      }))}
      text={{ title: t("testimonials"), create: t("newTestimonial"), edit: t("editTestimonial"), empty: t("noTestimonials") }}
      blank={{ image: null, is_featured: false, is_visible: false, translations: bilingual({ client_name: "", company: "", position: "", content: "" }) }}
      groups={[{ fields: [
        { type: "text", name: "client_name", label: t("clientName"), localized: true },
        { type: "text", name: "company", label: t("company"), localized: true, optional: true },
        { type: "text", name: "position", label: t("position"), localized: true, optional: true },
        { type: "textarea", name: "content", label: t("quote"), localized: true, rows: 5 },
        { type: "media", name: "image", label: t("clientImage"), optional: true, kind: "image", folder: "testimonials" },
        { type: "switch", name: "is_featured", label: t("featuredFirst") },
        { type: "switch", name: "is_visible", label: t("approved") },
      ] }]}
    />
  );
}
