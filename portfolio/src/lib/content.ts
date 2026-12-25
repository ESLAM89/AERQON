import "server-only";
import { unstable_cache } from "next/cache";
import { cache } from "react";
import type { Locale } from "@/i18n/config";
import { builtIn, builtInSettings } from "@/lib/built-in";
import { isConfigured } from "@/lib/env";
import { CONTENT_TAG, fileUrl, firestore } from "@/lib/firebase";
import { defaults, mediaByIds, ordered, readSettings, rowOf, type Row } from "@/lib/store";
import { parseSiteText, platforms, type Availability, type SiteText } from "@/lib/validations/settings";
import type { MediaDoc, ProjectDoc } from "@/types/content";

export type Image = { url: string; width: number | null; height: number | null; mime: string };
export const toImage = (m: MediaDoc | null | undefined): Image | null =>
  m ? { url: fileUrl(m.path), width: m.width, height: m.height, mime: m.mime_type } : null;

/**
 * Reads for public pages. Results are kept until the owner saves something, or an hour.
 * A failed read throws, which leaves the last good page in place. The server's database
 * client can see drafts too, so each reader below picks only what is public.
 */
function published<A extends unknown[], T>(name: string, read: (...args: A) => Promise<T>) {
  return cache(unstable_cache(read, [name], { tags: [CONTENT_TAG], revalidate: 3600 }));
}

// Where the readers get their documents: Firestore, or the built-in content until a project is connected.
type Ids = (string | null | undefined)[];
const settingsDoc = async () => (isConfigured ? readSettings(firestore()) : { ...defaults, ...builtInSettings });
const mediaOf = async (ids: Ids): Promise<Media> => (isConfigured ? mediaByIds(firestore(), ids) : new Map());
const list = async <K extends keyof typeof builtIn>(name: K) => (isConfigured ? ordered(firestore(), name) : builtIn[name]);
const publishedProjects = async (): Promise<Row<ProjectDoc>[]> => {
  if (!isConfigured) return builtIn.projects;
  const { docs } = await firestore().collection("projects").where("publication", "==", "published").get();
  return docs.map((d) => rowOf<ProjectDoc>(d)!).sort((a, b) => a.sort_order - b.sort_order);
};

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
  availability: Availability;
  maintenance: boolean;
  gaId: string;
};

export const getSettings = published("settings", async (): Promise<SiteSettings> => {
  const s = await settingsDoc();
  const media = await mediaOf([s.logo_id, s.favicon_id, s.og_image_id, s.profile_image_id, s.cv_en_id, s.cv_ar_id]);
  const file = (id: string | null) => media.get(id ?? "");
  const cv = (id: string | null) => { const m = file(id); return m ? fileUrl(m.path) : null; };
  return {
    text: { en: parseSiteText(s.content.en), ar: parseSiteText(s.content.ar) },
    defaultLocale: s.default_locale,
    enabledLocales: s.enabled_locales,
    colors: { primary: s.primary_color, secondary: s.secondary_color, accent: s.accent_color },
    logo: toImage(file(s.logo_id)),
    favicon: toImage(file(s.favicon_id)),
    ogImage: toImage(file(s.og_image_id)),
    profileImage: toImage(file(s.profile_image_id)),
    cv: { en: cv(s.cv_en_id), ar: cv(s.cv_ar_id) },
    email: s.contact_email,
    whatsapp: s.whatsapp_number,
    formEnabled: s.contact_form_enabled,
    availability: s.availability,
    maintenance: s.maintenance_mode,
    gaId: s.ga_id,
  };
});

export const getSocialLinks = published("social", async () => {
  const { links } = await settingsDoc();
  return platforms.flatMap((platform) => {
    const link = links[platform];
    return link?.url && link.is_visible ? [{ platform, url: link.url }] : [];
  });
});

// --------------------------------------------------------------- projects
type Picture = Image & { alt: string };
type Media = Map<string, Row<MediaDoc>>;

function pictures(images: ProjectDoc["images"], media: Media, locale: Locale, title: string) {
  const all = images.flatMap((i) => {
    const image = toImage(media.get(i.media_id));
    return image ? [{ ...image, alt: (locale === "ar" ? i.alt_ar : i.alt_en) || title, isCover: i.is_cover }] : [];
  });
  const cover = all.find((i) => i.isCover) ?? null;
  return { cover: cover as Picture | null, gallery: all.filter((i) => !i.isCover) as Picture[] };
}

export type ProjectCard = {
  id: string;
  slug: string;
  title: string;
  summary: string;
  status: ProjectDoc["status"];
  featured: boolean;
  technologies: string[];
  category: { slug: string; name: string } | null;
  cover: Picture | null;
  updatedAt: string;
};

export const getProjects = published("projects", async (locale: Locale): Promise<ProjectCard[]> => {
  const [projects, categories] = await Promise.all([publishedProjects(), list("categories")]);
  const media = await mediaOf(projects.map((p) => p.images.find((i) => i.is_cover)?.media_id));
  return projects.flatMap((p) => {
    const t = p.translations[locale];
    if (!t.title) return [];
    const category = categories.find((c) => c.id === p.category_id && c.is_active);
    return [
      {
        id: p.id,
        slug: p.slug,
        title: t.title,
        summary: t.short_description,
        status: p.status,
        featured: p.is_featured,
        technologies: p.technologies,
        category: category ? { slug: category.slug, name: category.translations[locale].name } : null,
        cover: pictures(p.images, media, locale, t.title).cover,
        updatedAt: p.updated_at,
      },
    ];
  });
});

/** Turns a stored project into what the detail page shows. Also used by the admin preview. */
export async function toProjectDetail(p: Row<ProjectDoc>, locale: Locale) {
  const t = p.translations[locale];
  if (!t.title) return null;
  const [media, categories] = await Promise.all([mediaOf(p.images.map((i) => i.media_id)), list("categories")]);
  const category = categories.find((c) => c.id === p.category_id && c.is_active);
  return {
    id: p.id,
    slug: p.slug,
    status: p.status,
    clientName: p.client_name,
    technologies: p.technologies,
    categorySlug: category?.slug ?? null,
    category: category?.translations[locale].name ?? null,
    links: { live: p.live_url, googlePlay: p.google_play_url, appStore: p.app_store_url, github: p.github_url },
    publishedAt: p.published_at,
    updatedAt: p.updated_at,
    title: t.title,
    summary: t.short_description,
    content: t.content,
    problem: t.problem,
    solution: t.solution,
    features: t.features,
    responsibilities: t.responsibilities,
    process: t.process,
    challenges: t.challenges,
    duration: t.duration,
    seoTitle: t.seo_title,
    seoDescription: t.seo_description,
    ...pictures(p.images, media, locale, t.title),
  };
}
export type ProjectDetail = NonNullable<Awaited<ReturnType<typeof toProjectDetail>>>;

export const getProject = published("project", async (slug: string, locale: Locale) => {
  const project = (await publishedProjects()).find((p) => p.slug === slug);
  return project ? toProjectDetail(project, locale) : null;
});

// ------------------------------------------- services, skills, testimonials
export const getServices = published("services", async (locale: Locale) =>
  (await list("services")).filter((s) => s.is_active).map((s) => {
    const t = s.translations[locale];
    return { id: s.id, slug: s.slug, icon: s.icon, title: t.title, description: t.description, features: t.features, clients: t.target_clients, cta: t.cta_label };
  }),
);
export type Service = Awaited<ReturnType<typeof getServices>>[number];

export const getSkills = published("skills", async (locale: Locale) => {
  const skills = (await list("skills")).filter((s) => s.is_visible);
  const media = await mediaOf(skills.map((s) => s.logo_id));
  return skills.map((s) => ({
    id: s.id,
    name: (locale === "ar" && s.name_ar) || s.name,
    icon: s.icon,
    category: s.category,
    logo: toImage(media.get(s.logo_id ?? "")),
  }));
});
export type Skill = Awaited<ReturnType<typeof getSkills>>[number];

export const getTestimonials = published("testimonials", async (locale: Locale) => {
  const visible = (await list("testimonials")).filter((t) => t.is_visible);
  const media = await mediaOf(visible.map((t) => t.image_id));
  return visible
    .sort((a, b) => Number(b.is_featured) - Number(a.is_featured))
    .map((r) => {
      const t = r.translations[locale];
      return { id: r.id, image: toImage(media.get(r.image_id ?? "")), name: t.client_name, company: t.company, position: t.position, content: t.content };
    });
});
