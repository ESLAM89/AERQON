import { z } from "zod";
import { locales } from "@/i18n/config";
import { both, isUrl, lines, mediaRef, requiredText, text } from "./shared";

export const availabilities = ["available", "limited", "unavailable"] as const;
export type Availability = (typeof availabilities)[number];
export const platforms = ["linkedin", "github", "facebook", "instagram", "website"] as const;
export type Platform = (typeof platforms)[number];

const step = z.object({ title: text(80), text: text(400) });

const aboutText = z.object({
  about_introduction: text(1500),
  about_background: text(3000),
  about_philosophy: text(3000),
  about_expertise: text(3000),
  about_business: text(3000),
  process: z.array(step).max(10, "tooMany").transform((v) => v.filter((s) => s.title || s.text)),
  highlights: lines(8),
  availability_note: text(160),
});
const siteText = z.object({
  site_name: requiredText(60),
  professional_title: requiredText(120),
  tagline: text(160),
  hero_headline: requiredText(160),
  hero_description: text(600),
  home_intro: text(1200),
  seo_title: text(120),
  seo_description: text(320),
  footer_text: text(300),
  maintenance_message: text(300),
});

/** What `site_settings.content` holds per language. Tolerant: missing keys read as empty. */
const storedText = z.object({
  site_name: z.string().catch("ESLAM HESSEN"),
  professional_title: z.string().catch(""),
  tagline: z.string().catch(""),
  hero_headline: z.string().catch(""),
  hero_description: z.string().catch(""),
  home_intro: z.string().catch(""),
  about_introduction: z.string().catch(""),
  about_background: z.string().catch(""),
  about_philosophy: z.string().catch(""),
  about_expertise: z.string().catch(""),
  about_business: z.string().catch(""),
  process: z.array(z.object({ title: z.string(), text: z.string() })).catch([]),
  highlights: z.array(z.string()).catch([]),
  availability_note: z.string().catch(""),
  seo_title: z.string().catch(""),
  seo_description: z.string().catch(""),
  footer_text: z.string().catch(""),
  maintenance_message: z.string().catch(""),
});
export type SiteText = z.infer<typeof storedText>;
export const parseSiteText = (value: unknown): SiteText => storedText.parse(value ?? {});

export const aboutSchema = z.object({
  availability: z.enum(availabilities),
  profile_image: mediaRef.nullable(),
  cv_en: mediaRef.nullable(),
  cv_ar: mediaRef.nullable(),
  content: both(aboutText),
});

const color = z.string().regex(/^#[0-9A-Fa-f]{6}$/, "color");
export const siteSchema = z
  .object({
    default_locale: z.enum(locales),
    enabled_locales: z.array(z.enum(locales)).min(1, "required"),
    primary_color: color,
    secondary_color: color,
    accent_color: color,
    logo: mediaRef.nullable(),
    favicon: mediaRef.nullable(),
    og_image: mediaRef.nullable(),
    ga_id: text(24).refine((v) => v === "" || /^G-[A-Z0-9]{4,20}$/.test(v), "gaId"),
    maintenance_mode: z.boolean(),
    content: both(siteText),
  })
  .refine((s) => s.enabled_locales.includes(s.default_locale), { message: "defaultLocale", path: ["default_locale"] });

const hosts: Partial<Record<Platform, string>> = {
  linkedin: "linkedin.com",
  github: "github.com",
  facebook: "facebook.com",
  instagram: "instagram.com",
};
const social = (platform: Platform) => {
  const allowed = hosts[platform];
  return z.object({
    url: z
      .string()
      .trim()
      .max(300, "tooLong")
      .refine(
        (v) => {
          if (v === "") return true;
          if (!isUrl(v, ["https:"])) return false;
          const host = new URL(v).hostname;
          return !allowed || host === allowed || host.endsWith(`.${allowed}`);
        },
        allowed ? "socialUrl" : "httpsUrl",
      ),
    is_visible: z.boolean(),
  });
};

export const contactSchema = z.object({
  contact_email: z
    .string()
    .trim()
    .max(254, "tooLong")
    .refine((v) => v === "" || z.email().safeParse(v).success, "email"),
  // Accepts "+20 100 123 4567"; stores digits only, as wa.me links need.
  whatsapp_number: z
    .string()
    .transform((v) => v.replace(/[\s()+-]/g, "").replace(/^00/, ""))
    .refine((v) => v === "" || /^[1-9][0-9]{7,14}$/.test(v), "whatsapp"),
  contact_form_enabled: z.boolean(),
  links: z.object({
    linkedin: social("linkedin"),
    github: social("github"),
    facebook: social("facebook"),
    instagram: social("instagram"),
    website: social("website"),
  }),
});
