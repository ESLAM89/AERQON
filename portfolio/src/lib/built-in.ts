import "server-only";
import type { Collections, Row } from "@/lib/store";
import type { SettingsDoc } from "@/types/content";
import * as seed from "../../scripts/seed-data.mjs";

// What the site shows while no Firebase project is connected: scripts/seed-data.mjs, with its projects public.
// The contact form needs somewhere to save messages, so it stays closed.
const UPDATED = "2026-12-25T00:00:00.000Z";
const rows = <T extends { slug?: string; name?: string }>(items: T[]) =>
  items.map((item, i) => ({ ...item, id: (item.slug ?? item.name)!, sort_order: i + 1, created_at: UPDATED, updated_at: UPDATED }));

export const builtInSettings = { ...seed.settingsDoc, contact_form_enabled: false, updated_at: UPDATED } as Partial<SettingsDoc>;

export const builtIn = {
  categories: rows(seed.categories.map(seed.categoryDoc)),
  services: rows(seed.services.map(seed.serviceDoc)),
  skills: rows(seed.skills.map(seed.skillDoc)),
  testimonials: [],
  projects: rows(
    seed.projects.map((p) => ({
      ...seed.projectDoc(p, p.category),
      publication: "published",
      is_featured: true,
    })),
  ),
} as unknown as { [K in "projects" | "categories" | "services" | "skills" | "testimonials"]: Row<Collections[K]>[] };
