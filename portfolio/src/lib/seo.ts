import "server-only";
import type { Metadata } from "next";
import { locales, type Locale } from "@/i18n/config";
import { getSettings, type Image } from "@/lib/content";
import { siteUrl } from "@/lib/env";

/** Title, description, canonical, language alternates and share cards for one public page. */
export async function pageMetadata({ locale, path = "", title, description, image, article }: {
  locale: Locale; path?: string; title?: string; description?: string; image?: Image | null; article?: boolean;
}): Promise<Metadata> {
  const settings = await getSettings();
  const text = settings.text[locale];
  const fullTitle = title ? `${title} | ${text.site_name}` : text.seo_title || text.site_name;
  const summary = (description || text.seo_description).slice(0, 320);
  const share = image ?? settings.ogImage;
  const images = share
    ? [{ url: share.url, width: share.width ?? undefined, height: share.height ?? undefined, alt: fullTitle }]
    : [{ url: `/images/og-${locale}.png`, width: 1200, height: 630, alt: fullTitle }];
  const enabled = locales.filter((l) => settings.enabledLocales.includes(l));

  return {
    title: fullTitle,
    description: summary,
    alternates: {
      canonical: `/${locale}${path}`,
      languages: {
        ...Object.fromEntries(enabled.map((l) => [l, `/${l}${path}`])),
        "x-default": `/${settings.defaultLocale}${path}`,
      },
    },
    openGraph: {
      type: article ? "article" : "website",
      siteName: text.site_name,
      title: fullTitle,
      description: summary,
      url: `/${locale}${path}`,
      locale: locale === "ar" ? "ar_EG" : "en_US",
      alternateLocale: enabled.filter((l) => l !== locale).map((l) => (l === "ar" ? "ar_EG" : "en_US")),
      images,
    },
    twitter: { card: "summary_large_image", title: fullTitle, description: summary, images },
  };
}

export const absolute = (path: string) => `${siteUrl}${path}`;

/** JSON-LD script. `<` is escaped so stored text can never close the tag. */
export function jsonLd(data: Record<string, unknown>) {
  return { __html: JSON.stringify({ "@context": "https://schema.org", ...data }).replace(/</g, "\\u003c") };
}

export async function personSchema(locale: Locale, sameAs: string[]) {
  const settings = await getSettings();
  const text = settings.text[locale];
  return {
    "@type": "Person",
    "@id": absolute("/#person"),
    name: text.site_name,
    jobTitle: text.professional_title,
    description: text.seo_description || undefined,
    url: absolute(`/${locale}`),
    image: settings.profileImage?.url,
    email: settings.email || undefined,
    sameAs: sameAs.length ? sameAs : undefined,
  };
}
