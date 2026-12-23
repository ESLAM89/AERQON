"use server";
import { z } from "zod";
import { ActionError, adminAction, throwDb } from "@/lib/auth/action";
import { removeMedia } from "@/lib/media-store";
import {
  categorySchema, projectSchema, publicationStatuses, serviceSchema, skillSchema, testimonialSchema,
} from "@/lib/validations/content";
import { aboutSchema, contactSchema, platforms, siteSchema } from "@/lib/validations/settings";
import { uuid } from "@/lib/validations/shared";
import type { Json } from "@/types/database";

// ---------------------------------------------------------------- projects
export async function saveProject(input: unknown) {
  return adminAction(projectSchema, input, async ({ images, ...project }, { db }) => {
    const payload = {
      ...project,
      images: images.map((i) => ({ media_id: i.media.id, is_cover: i.is_cover, alt_en: i.alt_en, alt_ar: i.alt_ar })),
    };
    const { data, error } = await db.rpc("save_project", { p: payload as unknown as Json });
    throwDb(error);
    return { id: data as string };
  });
}

export async function setPublication(id: string, publication: string) {
  return adminAction(z.object({ id: uuid, publication: z.enum(publicationStatuses) }), { id, publication }, async (v, { db }) => {
    throwDb((await db.from("projects").update({ publication: v.publication }).eq("id", v.id).select("id").single()).error);
    return null;
  });
}

export async function duplicateProject(id: string) {
  return adminAction(uuid, id, async (source, { db }) => {
    const { data, error } = await db.rpc("duplicate_project", { source });
    throwDb(error);
    return { id: data as string };
  });
}

/** The project goes first. Its files are touched only after that has succeeded, and only if asked. */
export async function deleteProject(id: string, deleteFiles: boolean) {
  return adminAction(z.object({ id: uuid, deleteFiles: z.boolean() }), { id, deleteFiles }, async (v, { db }) => {
    const images = await db.from("project_images").select("media_id").eq("project_id", v.id);
    throwDb(images.error);
    throwDb((await db.from("projects").delete().eq("id", v.id).select("id").single()).error);
    if (v.deleteFiles) await removeMedia(db, images.data!.map((i) => i.media_id));
    return null;
  });
}

// ------------------------------------------------------------- collections
export async function saveCategory(input: unknown) {
  return adminAction(categorySchema, input, async (p, { db }) => {
    throwDb((await db.rpc("save_category", { p })).error);
    return null;
  });
}

export async function deleteCategory(id: string, reassignTo?: string) {
  return adminAction(z.object({ id: uuid, reassignTo: uuid.optional() }), { id, reassignTo }, async (v, { db }) => {
    throwDb((await db.rpc("delete_category", { target: v.id, reassign_to: v.reassignTo })).error);
    return null;
  });
}

export async function saveService(input: unknown) {
  return adminAction(serviceSchema, input, async (p, { db }) => {
    throwDb((await db.rpc("save_service", { p })).error);
    return null;
  });
}

export async function saveSkill(input: unknown) {
  return adminAction(skillSchema, input, async ({ id, logo, ...skill }, { db }) => {
    const row = { ...skill, logo_id: logo?.id ?? null };
    if (id) throwDb((await db.from("skills").update(row).eq("id", id).select("id").single()).error);
    else {
      const last = await db.from("skills").select("sort_order").order("sort_order", { ascending: false }).limit(1).maybeSingle();
      throwDb(last.error);
      throwDb((await db.from("skills").insert({ ...row, sort_order: (last.data?.sort_order ?? 0) + 1 })).error);
    }
    return null;
  });
}

export async function saveTestimonial(input: unknown) {
  return adminAction(testimonialSchema, input, async ({ image, ...t }, { db }) => {
    throwDb((await db.rpc("save_testimonial", { p: { ...t, image_id: image?.id ?? "" } })).error);
    return null;
  });
}

const removable = z.enum(["services", "skills", "testimonials"]);
export async function deleteItem(table: string, id: string) {
  return adminAction(z.object({ table: removable, id: uuid }), { table, id }, async (v, { db }) => {
    throwDb((await db.from(v.table).delete().eq("id", v.id).select("id").single()).error);
    return null;
  });
}

const flags = z.discriminatedUnion("table", [
  z.object({ table: z.literal("projects"), flag: z.literal("is_featured") }),
  z.object({ table: z.enum(["categories", "services"]), flag: z.literal("is_active") }),
  z.object({ table: z.enum(["skills", "testimonials"]), flag: z.literal("is_visible") }),
]);
export async function setFlag(table: string, flag: string, id: string, value: boolean) {
  return adminAction(z.object({ target: flags, id: uuid, value: z.boolean() }), { target: { table, flag }, id, value }, async (v, { db }) => {
    const { error } = await db.from(v.target.table).update({ [v.target.flag]: v.value } as never).eq("id", v.id).select("id").single();
    throwDb(error);
    return null;
  });
}

const sortable = z.enum(["projects", "categories", "services", "skills", "testimonials"]);
export async function reorder(table: string, ids: string[]) {
  return adminAction(z.object({ table: sortable, ids: z.array(uuid).max(1000) }), { table, ids }, async (v, { db }) => {
    throwDb((await db.rpc("reorder_items", { target: v.table, ids: v.ids })).error);
    return null;
  });
}

// ---------------------------------------------------------------- settings
type Admin = Parameters<Parameters<typeof adminAction>[2]>[1];

/** Merges edited texts into the stored ones, so the About and Settings forms never erase each other. */
async function mergedContent({ db }: Admin, patch: Record<"en" | "ar", object>) {
  const { data, error } = await db.from("site_settings").select("content").single();
  throwDb(error);
  const stored = data!.content as Record<"en" | "ar", object>;
  return { en: { ...stored.en, ...patch.en }, ar: { ...stored.ar, ...patch.ar } } as unknown as NonNullable<Json>;
}

export async function saveAbout(input: unknown) {
  return adminAction(aboutSchema, input, async (v, admin) => {
    const { error } = await admin.db.from("site_settings").update({
      availability: v.availability,
      profile_image_id: v.profile_image?.id ?? null,
      cv_en_id: v.cv_en?.id ?? null,
      cv_ar_id: v.cv_ar?.id ?? null,
      content: await mergedContent(admin, v.content),
    }).eq("id", true);
    throwDb(error);
    return null;
  });
}

export async function saveSite(input: unknown) {
  return adminAction(siteSchema, input, async ({ logo, favicon, og_image, content, ...v }, admin) => {
    const { error } = await admin.db.from("site_settings").update({
      ...v,
      logo_id: logo?.id ?? null,
      favicon_id: favicon?.id ?? null,
      og_image_id: og_image?.id ?? null,
      content: await mergedContent(admin, content),
    }).eq("id", true);
    throwDb(error);
    return null;
  });
}

export async function saveContact(input: unknown) {
  return adminAction(contactSchema, input, async ({ links, ...v }, { db }) => {
    throwDb((await db.from("site_settings").update(v).eq("id", true)).error);
    const rows = platforms.map((platform, i) => ({ platform, sort_order: i + 1, ...links[platform] }));
    throwDb((await db.from("social_links").upsert(rows, { onConflict: "platform" })).error);
    return null;
  });
}

/** One-tap switches on the overview page. */
export async function setSiteStatus(input: unknown) {
  const schema = z.object({ availability: aboutSchema.shape.availability, maintenance_mode: z.boolean() }).partial();
  return adminAction(schema, input, async (v, { db }) => {
    if (Object.keys(v).length === 0) throw new ActionError("invalid");
    throwDb((await db.from("site_settings").update(v).eq("id", true)).error);
    return null;
  });
}
