import { z } from "zod";
import { both, lines, mediaRef, optionalUrl, requiredText, slug, text, uuid } from "./shared";

const id = uuid.optional();

export const publicationStatuses = ["draft", "published", "archived"] as const;
export const projectStatuses = ["concept", "in_development", "completed", "live", "on_hold"] as const;
export const skillCategories = ["mobile", "backend", "apis", "tools", "design"] as const;

// ---------------------------------------------------------------- projects
export const contentBlock = z.object({
  type: z.enum(["paragraph", "heading", "list", "quote"]),
  text: z.string().max(5000, "tooLong"),
});
export type ContentBlock = z.infer<typeof contentBlock>;

const projectText = z.object({
  title: text(120),
  short_description: text(300),
  content: z.array(contentBlock).max(60, "tooMany"),
  problem: text(4000),
  solution: text(4000),
  features: lines(),
  responsibilities: lines(),
  process: lines(),
  challenges: z.array(z.object({ challenge: text(1000), solution: text(2000) })).max(20, "tooMany"),
  duration: text(80),
  seo_title: text(120),
  seo_description: text(320),
});

export const projectSchema = z
  .object({
    id,
    slug,
    category_id: z.union([uuid, z.literal("")]),
    status: z.enum(projectStatuses),
    publication: z.enum(publicationStatuses),
    is_featured: z.boolean(),
    client_name: text(120),
    technologies: lines(),
    live_url: optionalUrl,
    google_play_url: optionalUrl,
    app_store_url: optionalUrl,
    github_url: optionalUrl,
    images: z
      .array(z.object({ media: mediaRef, is_cover: z.boolean(), alt_en: text(200), alt_ar: text(200) }))
      .max(40, "tooMany")
      .refine((v) => v.filter((i) => i.is_cover).length <= 1, "invalid"),
    translations: both(projectText),
  })
  .superRefine((p, ctx) => {
    // A draft needs a name in one language; a public project needs both complete.
    if (p.publication === "published") {
      for (const locale of ["en", "ar"] as const)
        for (const field of ["title", "short_description"] as const)
          if (!p.translations[locale][field])
            ctx.addIssue({ code: "custom", message: "requiredToPublish", path: ["translations", locale, field] });
    } else if (!p.translations.en.title && !p.translations.ar.title) {
      ctx.addIssue({ code: "custom", message: "required", path: ["translations", "en", "title"] });
    }
  });
export type ProjectInput = z.input<typeof projectSchema>;

// -------------------------------------------------------------- categories
export const categorySchema = z.object({
  id,
  slug,
  icon: requiredText(40),
  is_active: z.boolean(),
  translations: both(z.object({ name: requiredText(80), description: text(400) })),
});

// ---------------------------------------------------------------- services
export const serviceSchema = z.object({
  id,
  slug,
  icon: requiredText(40),
  is_active: z.boolean(),
  translations: both(
    z.object({
      title: requiredText(120),
      description: requiredText(1500),
      features: lines(12),
      target_clients: text(300),
      cta_label: text(60),
    }),
  ),
});

// ------------------------------------------------------------------ skills
export const skillSchema = z.object({
  id,
  name: requiredText(60),
  name_ar: text(60),
  icon: requiredText(40),
  logo: mediaRef.nullable(),
  category: z.enum(skillCategories),
  is_visible: z.boolean(),
});

// ------------------------------------------------------------ testimonials
export const testimonialSchema = z.object({
  id,
  image: mediaRef.nullable(),
  is_featured: z.boolean(),
  is_visible: z.boolean(),
  translations: both(
    z.object({ client_name: requiredText(120), company: text(160), position: text(120), content: requiredText(2000) }),
  ),
});
