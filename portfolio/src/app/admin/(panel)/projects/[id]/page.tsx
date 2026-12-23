import { notFound } from "next/navigation";
import { LocalTime, PageTitle } from "@/components/admin/bits";
import { ProjectForm } from "@/components/admin/project-form";
import { Badge } from "@/components/ui/badge";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { PROJECT_SELECT } from "@/lib/content";
import { mediaRefOf } from "@/lib/media-store";
import { uuid } from "@/lib/validations/shared";

const blankText = {
  title: "", short_description: "", content: [], problem: "", solution: "", features: [], responsibilities: [], process: [],
  challenges: [], duration: "", seo_title: "", seo_description: "",
};

/** `/admin/projects/new` and `/admin/projects/<id>` share one editor. */
export default async function ProjectEditorPage({ params }: PageProps<"/admin/projects/[id]">) {
  const { db } = await requireAdmin();
  const [{ id }, { locale, t }] = await Promise.all([params, getAdminI18n()]);
  const isNew = id === "new";
  if (!isNew && !uuid.safeParse(id).success) notFound();

  const [categories, project] = await Promise.all([
    db.from("categories").select("id, category_translations(locale, name)").order("sort_order"),
    isNew ? null : db.from("projects").select(PROJECT_SELECT).eq("id", id).maybeSingle(),
  ]);
  const error = categories.error ?? project?.error;
  if (error) throw new Error(error.message);
  const p = project?.data;
  if (!isNew && !p) notFound();

  const textFor = (l: "en" | "ar") => {
    const row = p?.project_translations.find((x) => x.locale === l);
    if (!row) return structuredClone(blankText);
    return Object.fromEntries(Object.keys(blankText).map((key) => [key, row[key as keyof typeof blankText]]));
  };
  const values = {
    id: p?.id,
    slug: p?.slug ?? "",
    category_id: p?.category_id ?? "",
    status: p?.status ?? "in_development",
    publication: p?.publication ?? "draft",
    is_featured: p?.is_featured ?? false,
    client_name: p?.client_name ?? "",
    technologies: p?.technologies ?? [],
    live_url: p?.live_url ?? "",
    google_play_url: p?.google_play_url ?? "",
    app_store_url: p?.app_store_url ?? "",
    github_url: p?.github_url ?? "",
    images: (p?.project_images ?? [])
      .toSorted((a, b) => a.sort_order - b.sort_order)
      .flatMap((i) => {
        const media = mediaRefOf(i.media);
        return media ? [{ media, is_cover: i.is_cover, alt_en: i.alt_en, alt_ar: i.alt_ar }] : [];
      }),
    translations: { en: textFor("en"), ar: textFor("ar") },
  };
  const title = p?.project_translations.find((x) => x.locale === locale)?.title || p?.slug;
  return (
    <>
      <PageTitle title={title ?? t("newProject")}>
        {p && (
          <p className="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm text-muted">
            <Badge tone={p.publication === "published" ? "success" : p.publication === "archived" ? "warning" : "neutral"}>{t(p.publication)}</Badge>
            <span>{t("created")}: <LocalTime value={p.created_at} /></span>
            <span>{t("updated")}: <LocalTime value={p.updated_at} withTime /></span>
          </p>
        )}
      </PageTitle>
      <ProjectForm
        key={id}
        values={values}
        categories={categories.data!.map((c) => ({ id: c.id, name: (c.category_translations.find((x) => x.locale === locale) ?? c.category_translations[0])?.name ?? "" }))}
      />
    </>
  );
}
