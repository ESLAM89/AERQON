// What each Firestore document holds. Dates are ISO strings in UTC, so they sort as text.
import type { Locale } from "@/i18n/config";
import type { Folder } from "@/lib/media";
import type { ContentBlock, projectStatuses, publicationStatuses, skillCategories } from "@/lib/validations/content";
import type { InquiryStatus } from "@/lib/validations/inquiry";
import type { Availability, Platform } from "@/lib/validations/settings";

export type Both<T> = Record<Locale, T>;
type Dates = { created_at: string; updated_at: string };

export type ProjectText = {
  title: string; short_description: string; content: ContentBlock[]; problem: string; solution: string;
  features: string[]; responsibilities: string[]; process: string[];
  challenges: { challenge: string; solution: string }[]; duration: string; seo_title: string; seo_description: string;
};
export type ProjectDoc = Dates & {
  slug: string;
  category_id: string;
  status: (typeof projectStatuses)[number];
  publication: (typeof publicationStatuses)[number];
  published_at: string | null;
  is_featured: boolean;
  sort_order: number;
  client_name: string;
  technologies: string[];
  live_url: string; google_play_url: string; app_store_url: string; github_url: string;
  images: { media_id: string; is_cover: boolean; alt_en: string; alt_ar: string }[];
  translations: Both<ProjectText>;
};
export type CategoryDoc = Dates & {
  slug: string; icon: string; is_active: boolean; sort_order: number;
  translations: Both<{ name: string; description: string }>;
};
export type ServiceDoc = Dates & {
  slug: string; icon: string; is_active: boolean; sort_order: number;
  translations: Both<{ title: string; description: string; features: string[]; target_clients: string; cta_label: string }>;
};
export type SkillDoc = Dates & {
  name: string; name_ar: string; icon: string; logo_id: string | null;
  category: (typeof skillCategories)[number]; is_visible: boolean; sort_order: number;
};
export type TestimonialDoc = Dates & {
  image_id: string | null; is_featured: boolean; is_visible: boolean; sort_order: number;
  translations: Both<{ client_name: string; company: string; position: string; content: string }>;
};
export type MediaDoc = Dates & {
  path: string; file_name: string; mime_type: string; size_bytes: number;
  width: number | null; height: number | null; folder: Folder;
};
export type InquiryDoc = Dates & {
  name: string; company: string; email: string; phone: string; country: string; project_type: string;
  budget: string; message: string; locale: Locale; status: InquiryStatus; is_read: boolean;
};
export type NoteDoc = { body: string; created_at: string };

export const settingsMedia = ["logo_id", "favicon_id", "og_image_id", "profile_image_id", "cv_en_id", "cv_ar_id"] as const;
export type SettingsDoc = Record<(typeof settingsMedia)[number], string | null> & {
  default_locale: Locale; enabled_locales: Locale[];
  primary_color: string; secondary_color: string; accent_color: string;
  contact_email: string; whatsapp_number: string; contact_form_enabled: boolean;
  availability: Availability; maintenance_mode: boolean; ga_id: string;
  links: Partial<Record<Platform, { url: string; is_visible: boolean }>>;
  content: Both<Record<string, unknown>>;
  updated_at: string;
};
