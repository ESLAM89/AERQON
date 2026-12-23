import "server-only";
import { cache } from "react";
import type { Locale } from "@/i18n/config";
import { supabaseUrl } from "@/lib/env";
import { publicClient } from "@/lib/supabase/public";
import type { ContentBlock } from "@/lib/validations/content";
import { parseSiteText, type Platform, type SiteText } from "@/lib/validations/settings";
import type { Database } from "@/types/database";

type Enums = Database["public"]["Enums"];
export type Image = { url: string; width: number | null; height: number | null; mime: string };
export type MediaRow = { bucket: string; path: string; width: number | null; height: number | null; mime_type: string };

export const MEDIA_COLUMNS = "id, bucket, path, width, height, mime_type, file_name";

export function fileUrl(file: { bucket: string; path: string }) {
  return `${supabaseUrl}/storage/v1/object/public/${file.bucket}/${file.path}`;
}
export const toImage = (m: MediaRow | null): Image | null =>
  m && { url: fileUrl(m), width: m.width, height: m.height, mime: m.mime_type };

/** PostgREST failures must throw: a thrown error keeps the last good page in the cache. */
function must<T>({ data, error }: { data: T; error: { message: string } | null }): NonNullable<T> {
  if (error || data == null) throw new Error(`Content query failed: ${error?.message ?? "no data"}`);
  return data;
}

// --------------------------------------------------------------- settings
export type SiteSettings = {
  text: Record<Locale, SiteText>;
  defaultLocale: Locale;
  enabledLocales: Locale[];
  colors: { primary: string; secondary: string; accent: string };
  logo: Image | null;
  favicon: Image | null;
  ogImage: Image | null;
  profileImage: Image | null;
  cv: Record<Locale, string | null>;
  email: string;
  whatsapp: string;
  formEnabled: boolean;
  availability: Enums["availability"];
  maintenance: boolean;
  gaId: string;
};

export const SETTINGS_SELECT = `*,
  logo:media_library!site_settings_logo_id_fkey(${MEDIA_COLUMNS}),
  favicon:media_library!site_settings_favicon_id_fkey(${MEDIA_COLUMNS}),
  og_image:media_library!site_settings_og_image_id_fkey(${MEDIA_COLUMNS}),
  profile_image:media_library!site_settings_profile_image_id_fkey(${MEDIA_COLUMNS}),
  cv_en:media_library!site_settings_cv_en_id_fkey(${MEDIA_COLUMNS}),
  cv_ar:media_library!site_settings_cv_ar_id_fkey(${MEDIA_COLUMNS})` as const;

export const getSettings = cache(async (): Promise<SiteSettings> => {
  const s = must(await publicClient().from("site_settings").select(SETTINGS_SELECT).single());
  const content = s.content as Record<Locale, unknown>;
  return {
    text: { en: parseSiteText(content.en), ar: parseSiteText(content.ar) },
    defaultLocale: s.default_locale,
    enabledLocales: s.enabled_locales,
    colors: { primary: s.primary_color, secondary: s.secondary_color, accent: s.accent_color },
    logo: toImage(s.logo),
    favicon: toImage(s.favicon),
    ogImage: toImage(s.og_image),
    profileImage: toImage(s.profile_image),
    cv: { en: s.cv_en && fileUrl(s.cv_en), ar: s.cv_ar && fileUrl(s.cv_ar) },
    email: s.contact_email,
    whatsapp: s.whatsapp_number,
    formEnabled: s.contact_form_enabled,
    availability: s.availability,
    maintenance: s.maintenance_mode,
    gaId: s.ga_id,
  };
});

export const getSocialLinks = cache(async () => {
  const rows = must(await publicClient().from("social_links").select("platform, url").order("sort_order"));
  return rows as { platform: Platform; url: string }[];
});

// --------------------------------------------------------------- projects
export const PROJECT_SELECT = `*, category:categories(slug, icon, category_translations(locale, name)),
  project_translations(*), project_images(id, is_cover, alt_en, alt_ar, sort_order, media:media_library(${MEDIA_COLUMNS}))` as const;

const CARD_SELECT = `id, slug, status, is_featured, technologies, updated_at,
  category:categories(slug, icon, category_translations(locale, name)),
  project_translations(locale, title, short_description),
  project_images(is_cover, alt_en, alt_ar, sort_order, media:media_library(${MEDIA_COLUMNS}))` as const;

type Picture = Image & { alt: string };
type ImageRow = { is_cover: boolean; alt_en: string; alt_ar: string; sort_order: number; media: MediaRow | null };

function pictures(rows: ImageRow[], locale: Locale, title: string) {
  const all = [...rows]
    .sort((a, b) => a.sort_order - b.sort_order)
    .flatMap((r) => {
      const image = toImage(r.media);
      return image ? [{ ...image, alt: (locale === "ar" ? r.alt_ar : r.alt_en) || title, isCover: r.is_cover }] : [];
    });
  const cover = all.find((i) => i.isCover) ?? null;
  return { cover: cover as Picture | null, gallery: all.filter((i) => !i.isCover) as Picture[] };
}

function byLocale<T extends { locale: string }>(rows: T[] | null | undefined, locale: Locale) {
  return rows?.find((r) => r.locale === locale);
}

export type ProjectCard = {
  id: string;
  slug: string;
  title: string;
  summary: string;
  status: Enums["project_status"];
  featured: boolean;
  technologies: string[];
  category: { slug: string; name: string } | null;
  cover: Picture | null;
  updatedAt: string;
};

export const getProjects = cache(async (locale: Locale): Promise<ProjectCard[]> => {
  const rows = must(
    await publicClient().from("projects").select(CARD_SELECT).eq("publication", "published").order("sort_order"),
  );
  return rows.flatMap((p) => {
    const t = byLocale(p.project_translations, locale);
    if (!t?.title) return [];
    const category = byLocale(p.category?.category_translations, locale);
    return [
      {
        id: p.id,
        slug: p.slug,
        title: t.title,
        summary: t.short_description,
        status: p.status,
        featured: p.is_featured,
        technologies: p.technologies,
        category: p.category && category ? { slug: p.category.slug, name: category.name } : null,
        cover: pictures(p.project_images, locale, t.title).cover,
        updatedAt: p.updated_at,
      },
    ];
  });
});

/** Turns a row selected with PROJECT_SELECT into what the detail page shows. Also used by the admin preview. */
export function toProjectDetail(p: ProjectRow, locale: Locale) {
  const t = byLocale(p.project_translations, locale);
  if (!t?.title) return null;
  const category = byLocale(p.category?.category_translations, locale);
  return {
    id: p.id,
    slug: p.slug,
    status: p.status,
    clientName: p.client_name,
    technologies: p.technologies,
    categorySlug: p.category?.slug ?? null,
    category: category?.name ?? null,
    links: { live: p.live_url, googlePlay: p.google_play_url, appStore: p.app_store_url, github: p.github_url },
    publishedAt: p.published_at,
    updatedAt: p.updated_at,
    title: t.title,
    summary: t.short_description,
    content: t.content as ContentBlock[],
    problem: t.problem,
    solution: t.solution,
    features: t.features,
    responsibilities: t.responsibilities,
    process: t.process,
    challenges: t.challenges as { challenge: string; solution: string }[],
    duration: t.duration,
    seoTitle: t.seo_title,
    seoDescription: t.seo_description,
    ...pictures(p.project_images, locale, t.title),
  };
}
export type ProjectDetail = NonNullable<ReturnType<typeof toProjectDetail>>;

const projectQuery = (slug: string) =>
  publicClient().from("projects").select(PROJECT_SELECT).eq("slug", slug).eq("publication", "published").maybeSingle();
export type ProjectRow = NonNullable<Awaited<ReturnType<typeof projectQuery>>["data"]>;

export const getProject = cache(async (slug: string, locale: Locale) => {
  const { data, error } = await projectQuery(slug);
  if (error) throw new Error(`Content query failed: ${error.message}`);
  return data && toProjectDetail(data, locale);
});

// ------------------------------------------- services, skills, testimonials
export const getServices = cache(async (locale: Locale) => {
  const rows = must(
    await publicClient().from("services").select("id, slug, icon, service_translations(*)").order("sort_order"),
  );
  return rows.flatMap((s) => {
    const t = byLocale(s.service_translations, locale);
    return t
      ? [{ id: s.id, slug: s.slug, icon: s.icon, title: t.title, description: t.description, features: t.features, clients: t.target_clients, cta: t.cta_label }]
      : [];
  });
});
export type Service = Awaited<ReturnType<typeof getServices>>[number];

export const getSkills = cache(async (locale: Locale) => {
  const rows = must(
    await publicClient().from("skills").select(`id, name, name_ar, icon, category, logo:media_library(${MEDIA_COLUMNS})`).order("sort_order"),
  );
  return rows.map((s) => ({
    id: s.id,
    name: (locale === "ar" && s.name_ar) || s.name,
    icon: s.icon,
    category: s.category,
    logo: toImage(s.logo),
  }));
});
export type Skill = Awaited<ReturnType<typeof getSkills>>[number];

export const getTestimonials = cache(async (locale: Locale) => {
  const rows = must(
    await publicClient()
      .from("testimonials")
      .select(`id, is_featured, image:media_library(${MEDIA_COLUMNS}), testimonial_translations(*)`)
      .order("is_featured", { ascending: false })
      .order("sort_order"),
  );
  return rows.flatMap((r) => {
    const t = byLocale(r.testimonial_translations, locale);
    return t ? [{ id: r.id, image: toImage(r.image), name: t.client_name, company: t.company, position: t.position, content: t.content }] : [];
  });
});
