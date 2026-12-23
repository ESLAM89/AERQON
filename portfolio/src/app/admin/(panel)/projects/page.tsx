import { ProjectList, type AdminProject } from "@/components/admin/project-list";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { MEDIA_COLUMNS, toImage } from "@/lib/content";
import { publicationStatuses } from "@/lib/validations/content";

export default async function ProjectsPage({ searchParams }: PageProps<"/admin/projects">) {
  const { db } = await requireAdmin();
  const [{ locale }, { state }] = await Promise.all([getAdminI18n(), searchParams]);
  const { data, error } = await db
    .from("projects")
    .select(`id, slug, status, publication, is_featured, updated_at, category:categories(category_translations(locale, name)), project_translations(locale, title), project_images(is_cover, media:media_library(${MEDIA_COLUMNS}))`)
    .order("sort_order");
  if (error) throw new Error(error.message);
  const projects = data.map((p): AdminProject => ({
    id: p.id,
    slug: p.slug,
    title: p.project_translations.find((t) => t.locale === locale)?.title || p.project_translations.find((t) => t.title)?.title || p.slug,
    category: p.category?.category_translations.find((t) => t.locale === locale)?.name ?? null,
    status: p.status,
    publication: p.publication,
    featured: p.is_featured,
    updatedAt: p.updated_at,
    cover: toImage(p.project_images.find((i) => i.is_cover)?.media ?? null),
  }));
  const initial = publicationStatuses.find((s) => s === state) ?? "";
  return <ProjectList key={initial} projects={projects} initialFilter={initial} />;
}
