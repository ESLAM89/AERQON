import { notFound } from "next/navigation";
import { LocalTime, PageTitle } from "@/components/admin/bits";
import { ProjectForm } from "@/components/admin/project-form";
import { Badge } from "@/components/ui/badge";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { mediaRefOf } from "@/lib/media-store";
import { mediaByIds, ordered, rowOf } from "@/lib/store";
import { uuid } from "@/lib/validations/shared";
import type { ProjectDoc, ProjectText } from "@/types/content";

const blankText: ProjectText = {
  title: "", short_description: "", content: [], problem: "", solution: "", features: [], responsibilities: [], process: [],
  challenges: [], duration: "", seo_title: "", seo_description: "",
};

/** `/admin/projects/new` and `/admin/projects/<id>` share one editor. */
export default async function ProjectEditorPage({ params }: PageProps<"/admin/projects/[id]">) {
  const { db } = await requireAdmin();
  const [{ id }, { locale, t }] = await Promise.all([params, getAdminI18n()]);
  const isNew = id === "new";
  if (!isNew && !uuid.safeParse(id).success) notFound();

  const [categories, found] = await Promise.all([ordered(db, "categories"), isNew ? null : db.collection("projects").doc(id).get()]);
  const p = found && rowOf<ProjectDoc>(found);
  if (!isNew && !p) notFound();
  const media = await mediaByIds(db, p?.images.map((i) => i.media_id) ?? []);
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
    images: (p?.images ?? []).flatMap(({ media_id, ...i }) => {
      const ref = mediaRefOf(media.get(media_id));
      return ref ? [{ ...i, media: ref }] : [];
    }),
    translations: p?.translations ?? { en: structuredClone(blankText), ar: structuredClone(blankText) },
  };
  const title = p?.translations[locale].title || p?.slug;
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
        categories={categories.map((c) => ({ id: c.id, name: c.translations[locale].name }))}
      />
    </>
  );
}
