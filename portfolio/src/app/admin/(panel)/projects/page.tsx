import { ProjectList, type AdminProject } from "@/components/admin/project-list";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { toImage } from "@/lib/content";
import { mediaByIds, ordered } from "@/lib/store";
import { publicationStatuses } from "@/lib/validations/content";

export default async function ProjectsPage({ searchParams }: PageProps<"/admin/projects">) {
  const { db } = await requireAdmin();
  const [{ locale }, { state }] = await Promise.all([getAdminI18n(), searchParams]);
  const [rows, categories] = await Promise.all([ordered(db, "projects"), ordered(db, "categories")]);
  const coverOf = (p: (typeof rows)[number]) => p.images.find((i) => i.is_cover)?.media_id;
  const media = await mediaByIds(db, rows.map(coverOf));
  const projects = rows.map((p): AdminProject => ({
    id: p.id,
    slug: p.slug,
    title: p.translations[locale].title || p.translations.en.title || p.translations.ar.title || p.slug,
    category: categories.find((c) => c.id === p.category_id)?.translations[locale].name ?? null,
    status: p.status,
    publication: p.publication,
    featured: p.is_featured,
    updatedAt: p.updated_at,
    cover: toImage(media.get(coverOf(p) ?? "")),
  }));
  const initial = publicationStatuses.find((s) => s === state) ?? "";
  return <ProjectList key={initial} projects={projects} initialFilter={initial} />;
}
