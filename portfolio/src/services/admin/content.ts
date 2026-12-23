"use server";
import { randomUUID } from "node:crypto";
import type { Firestore, Transaction } from "firebase-admin/firestore";
import { z } from "zod";
import { ActionError, adminAction } from "@/lib/auth/action";
import { removeMedia } from "@/lib/media-store";
import { now, rowOf, settingsRef, type Collections } from "@/lib/store";
import {
  categorySchema, projectSchema, publicationStatuses, serviceSchema, skillSchema, testimonialSchema,
} from "@/lib/validations/content";
import { aboutSchema, contactSchema, siteSchema } from "@/lib/validations/settings";
import { uuid } from "@/lib/validations/shared";
import type { ProjectDoc, SettingsDoc } from "@/types/content";

type Managed = "projects" | "categories" | "services" | "skills" | "testimonials";
type Fields<K extends Managed> = Omit<Collections[K], "created_at" | "updated_at" | "sort_order">;

/** Files must still be in the library. Reading them in the transaction stops them being deleted meanwhile. */
async function requireMedia(db: Firestore, tx: Transaction, ids: (string | null | undefined)[]) {
  const refs = [...new Set(ids)].filter((id): id is string => Boolean(id)).map((id) => db.collection("media_library").doc(id));
  if (refs.length && (await tx.getAll(...refs)).some((d) => !d.exists)) throw new ActionError("notFound");
}

/** Creates the document at the end of the list, or updates it. `unique` fields may not match another document. */
async function save<K extends Managed>(db: Firestore, tx: Transaction, name: K, id: string | undefined, fields: Fields<K>, unique: (keyof Fields<K> & string)[]) {
  const all = db.collection(name);
  const ref = all.doc(id ?? randomUUID());
  if (unique.length) {
    let same: FirebaseFirestore.Query = all;
    for (const key of unique) same = same.where(key, "==", fields[key]);
    if ((await tx.get(same)).docs.some((d) => d.id !== ref.id)) throw new ActionError(unique.includes("slug" as never) ? "slugTaken" : "duplicate");
  }
  if (id) {
    if (!(await tx.get(ref)).exists) throw new ActionError("notFound");
    tx.update(ref, { ...fields, updated_at: now() });
  } else {
    const last = await tx.get(all.orderBy("sort_order", "desc").limit(1));
    tx.create(ref, { ...fields, sort_order: (last.docs[0]?.get("sort_order") ?? 0) + 1, created_at: now(), updated_at: now() });
  }
  return ref.id;
}

// ---------------------------------------------------------------- projects
/** Visitors never meet a half-translated project. Returns the date it first went live. */
function publicationDate(publication: ProjectDoc["publication"], translations: ProjectDoc["translations"], first: string | null) {
  if (publication !== "published") return first;
  if (Object.values(translations).some((t) => !t.title.trim() || !t.short_description.trim())) throw new ActionError("publishIncomplete");
  return first ?? now();
}

export async function saveProject(input: unknown) {
  return adminAction(projectSchema, input, async ({ id, images, ...project }, { db }) =>
    db.runTransaction(async (tx) => {
      const stored = id ? rowOf<ProjectDoc>(await tx.get(db.collection("projects").doc(id))) : null;
      if (project.category_id && !(await tx.get(db.collection("categories").doc(project.category_id))).exists) throw new ActionError("notFound");
      await requireMedia(db, tx, images.map((i) => i.media.id));
      const fields = {
        ...project,
        images: images.map(({ media, ...i }) => ({ ...i, media_id: media.id })),
        published_at: publicationDate(project.publication, project.translations, stored?.published_at ?? null),
      };
      return { id: await save(db, tx, "projects", id, fields, ["slug"]) };
    }),
  );
}

export async function setPublication(id: string, publication: string) {
  return adminAction(z.object({ id: uuid, publication: z.enum(publicationStatuses) }), { id, publication }, async (v, { db }) =>
    db.runTransaction(async (tx) => {
      const ref = db.collection("projects").doc(v.id);
      const p = rowOf<ProjectDoc>(await tx.get(ref));
      if (!p) throw new ActionError("notFound");
      tx.update(ref, { publication: v.publication, published_at: publicationDate(v.publication, p.translations, p.published_at), updated_at: now() });
      return null;
    }),
  );
}

export async function duplicateProject(id: string) {
  return adminAction(uuid, id, async (source, { db }) =>
    db.runTransaction(async (tx) => {
      const p = rowOf<ProjectDoc>(await tx.get(db.collection("projects").doc(source)));
      if (!p) throw new ActionError("notFound");
      const base = `${p.slug.slice(0, 70).replace(/-$/, "")}-copy`;
      const taken = new Set((await tx.get(db.collection("projects").select("slug"))).docs.map((d) => d.get("slug")));
      let slug = base;
      for (let n = 2; taken.has(slug); n++) slug = `${base}-${n}`;
      const named = (title: string, suffix: string) => title && `${title.slice(0, 110)} ${suffix}`;
      const { en, ar } = p.translations;
      const { id: _id, created_at: _c, updated_at: _u, sort_order: _s, ...rest } = p;
      const copy = {
        ...rest, slug, publication: "draft" as const, published_at: null, is_featured: false,
        translations: { en: { ...en, title: named(en.title, "(copy)") }, ar: { ...ar, title: named(ar.title, "(نسخة)") } },
      };
      return { id: await save(db, tx, "projects", undefined, copy, []) };
    }),
  );
}

/** The project goes first. Its files are touched only after that has succeeded, and only if asked. */
export async function deleteProject(id: string, deleteFiles: boolean) {
  return adminAction(z.object({ id: uuid, deleteFiles: z.boolean() }), { id, deleteFiles }, async (v, { db }) => {
    const ref = db.collection("projects").doc(v.id);
    const project = rowOf<ProjectDoc>(await ref.get());
    if (!project) throw new ActionError("notFound");
    await ref.delete();
    if (v.deleteFiles) await removeMedia(db, project.images.map((i) => i.media_id));
    return null;
  });
}

// ------------------------------------------------------------- collections
export async function saveCategory(input: unknown) {
  return adminAction(categorySchema, input, async ({ id, ...fields }, { db }) => {
    await db.runTransaction((tx) => save(db, tx, "categories", id, fields, ["slug"]));
    return null;
  });
}

/** Refuses to orphan projects: pass another category to move them to first. */
export async function deleteCategory(id: string, reassignTo?: string) {
  return adminAction(z.object({ id: uuid, reassignTo: uuid.optional() }), { id, reassignTo }, async (v, { db }) =>
    db.runTransaction(async (tx) => {
      const categories = db.collection("categories");
      const { docs } = await tx.get(db.collection("projects").where("category_id", "==", v.id));
      if (docs.length) {
        if (!v.reassignTo || v.reassignTo === v.id) throw new ActionError("inUse");
        if (!(await tx.get(categories.doc(v.reassignTo))).exists) throw new ActionError("notFound");
      }
      for (const d of docs) tx.update(d.ref, { category_id: v.reassignTo, updated_at: now() });
      tx.delete(categories.doc(v.id));
      return null;
    }),
  );
}

export async function saveService(input: unknown) {
  return adminAction(serviceSchema, input, async ({ id, ...fields }, { db }) => {
    await db.runTransaction((tx) => save(db, tx, "services", id, fields, ["slug"]));
    return null;
  });
}

export async function saveSkill(input: unknown) {
  return adminAction(skillSchema, input, async ({ id, logo, ...skill }, { db }) => {
    await db.runTransaction(async (tx) => {
      await requireMedia(db, tx, [logo?.id]);
      await save(db, tx, "skills", id, { ...skill, logo_id: logo?.id ?? null }, ["category", "name"]);
    });
    return null;
  });
}

export async function saveTestimonial(input: unknown) {
  return adminAction(testimonialSchema, input, async ({ id, image, ...t }, { db }) => {
    await db.runTransaction(async (tx) => {
      await requireMedia(db, tx, [image?.id]);
      await save(db, tx, "testimonials", id, { ...t, image_id: image?.id ?? null }, []);
    });
    return null;
  });
}

const removable = z.enum(["services", "skills", "testimonials"]);
export async function deleteItem(table: string, id: string) {
  return adminAction(z.object({ table: removable, id: uuid }), { table, id }, async (v, { db }) => {
    await db.collection(v.table).doc(v.id).delete({ exists: true });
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
    await db.collection(v.target.table).doc(v.id).update({ [v.target.flag]: v.value, updated_at: now() });
    return null;
  });
}

const sortable = z.enum(["projects", "categories", "services", "skills", "testimonials"]);
export async function reorder(table: string, ids: string[]) {
  return adminAction(z.object({ table: sortable, ids: z.array(uuid).min(1).max(400) }), { table, ids }, async (v, { db }) => {
    const batch = db.batch();
    v.ids.forEach((id, i) => batch.update(db.collection(v.table).doc(id), { sort_order: i + 1 }));
    await batch.commit();
    return null;
  });
}

// ---------------------------------------------------------------- settings
/** Changes only the given settings. Texts merge key by key, so the About and Settings forms never erase each other. */
async function saveSettings(db: Firestore, patch: Partial<SettingsDoc>) {
  await db.runTransaction(async (tx) => {
    const { logo_id, favicon_id, og_image_id, profile_image_id, cv_en_id, cv_ar_id } = patch;
    await requireMedia(db, tx, [logo_id, favicon_id, og_image_id, profile_image_id, cv_en_id, cv_ar_id]);
    tx.set(settingsRef(db), { ...patch, updated_at: now() }, { merge: true });
  });
}

export async function saveAbout(input: unknown) {
  return adminAction(aboutSchema, input, async ({ profile_image, cv_en, cv_ar, ...v }, { db }) => {
    await saveSettings(db, { ...v, profile_image_id: profile_image?.id ?? null, cv_en_id: cv_en?.id ?? null, cv_ar_id: cv_ar?.id ?? null });
    return null;
  });
}

export async function saveSite(input: unknown) {
  return adminAction(siteSchema, input, async ({ logo, favicon, og_image, ...v }, { db }) => {
    await saveSettings(db, { ...v, logo_id: logo?.id ?? null, favicon_id: favicon?.id ?? null, og_image_id: og_image?.id ?? null });
    return null;
  });
}

export async function saveContact(input: unknown) {
  return adminAction(contactSchema, input, async (v, { db }) => {
    await saveSettings(db, v);
    return null;
  });
}

/** One-tap switches on the overview page. */
export async function setSiteStatus(input: unknown) {
  const schema = z.object({ availability: aboutSchema.shape.availability, maintenance_mode: z.boolean() }).partial();
  return adminAction(schema, input, async (v, { db }) => {
    if (Object.keys(v).length === 0) throw new ActionError("invalid");
    await saveSettings(db, v);
    return null;
  });
}
