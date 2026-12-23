import type { MetadataRoute } from "next";
import { getProjects, getSettings } from "@/lib/content";
import { isConfigured, siteUrl } from "@/lib/env";

export const revalidate = 0; // The data behind it is cached and tagged.

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  if (!isConfigured) return [];
  const settings = await getSettings();
  const projects = await getProjects(settings.defaultLocale);
  const entry = (path: string, lastModified?: string) =>
    settings.enabledLocales.map((locale) => ({
      url: `${siteUrl}/${locale}${path}`,
      lastModified,
      alternates: { languages: Object.fromEntries(settings.enabledLocales.map((l) => [l, `${siteUrl}/${l}${path}`])) },
    }));
  return [
    ...["", "/about", "/projects", "/services", "/skills", "/contact"].flatMap((p) => entry(p)),
    ...projects.flatMap((p) => entry(`/projects/${p.slug}`, p.updatedAt)),
  ];
}
