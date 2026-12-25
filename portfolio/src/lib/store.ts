import "server-only";
import type { DocumentSnapshot, Firestore, Transaction } from "firebase-admin/firestore";
import type {
  CategoryDoc, InquiryDoc, MediaDoc, ProjectDoc, ServiceDoc, SettingsDoc, SkillDoc, TestimonialDoc,
} from "@/types/content";
import { settingsMedia } from "@/types/content";

export type Collections = {
  projects: ProjectDoc; categories: CategoryDoc; services: ServiceDoc; skills: SkillDoc;
  testimonials: TestimonialDoc; media_library: MediaDoc; inquiries: InquiryDoc;
};
export type Row<T> = T & { id: string };
export const now = () => new Date().toISOString();

export function rowOf<T>(doc: DocumentSnapshot): Row<T> | null {
  return doc.exists ? ({ ...(doc.data() as T), id: doc.id } as Row<T>) : null;
}

/** A whole collection in the owner's order. These hold tens of documents, not thousands. */
export async function ordered<K extends "projects" | "categories" | "services" | "skills" | "testimonials">(db: Firestore, name: K) {
  const { docs } = await db.collection(name).orderBy("sort_order").get();
  return docs.map((d) => rowOf<Collections[K]>(d)!);
}

export async function mediaByIds(db: Firestore, ids: (string | null | undefined)[]) {
  const wanted = [...new Set(ids.filter((id): id is string => Boolean(id)))];
  const docs = wanted.length ? await db.getAll(...wanted.map((id) => db.collection("media_library").doc(id))) : [];
  return new Map(docs.flatMap((d) => { const row = rowOf<MediaDoc>(d); return row ? [[row.id, row] as const] : []; }));
}

export const defaults: SettingsDoc = {
  default_locale: "en", enabled_locales: ["en", "ar"],
  primary_color: "#10243D", secondary_color: "#2563EB", accent_color: "#38BDF8",
  logo_id: null, favicon_id: null, og_image_id: null, profile_image_id: null, cv_en_id: null, cv_ar_id: null,
  contact_email: "", whatsapp_number: "", contact_form_enabled: true,
  availability: "available", maintenance_mode: false, ga_id: "", links: {}, content: { en: {}, ar: {} }, updated_at: "",
};
export const settingsRef = (db: Firestore) => db.collection("site").doc("settings");
/** The settings document. Works before setup has run, with defaults for whatever is missing. */
export async function readSettings(db: Firestore): Promise<SettingsDoc> {
  return { ...defaults, ...((await settingsRef(db).get()).data() as Partial<SettingsDoc> | undefined) };
}

/** IDs of every library file something still refers to. Inside a transaction, it also guards against a file being picked meanwhile. */
export async function mediaInUse(db: Firestore, tx?: Transaction) {
  const get = (q: FirebaseFirestore.Query) => (tx ? tx.get(q) : q.get());
  const [projects, skills, testimonials, settings] = await Promise.all([
    get(db.collection("projects").select("images")),
    get(db.collection("skills").select("logo_id")),
    get(db.collection("testimonials").select("image_id")),
    tx ? tx.get(settingsRef(db)) : settingsRef(db).get(),
  ]);
  return new Set<string>([
    ...projects.docs.flatMap((d) => (d.get("images") as ProjectDoc["images"]).map((i) => i.media_id)),
    ...skills.docs.map((d) => d.get("logo_id")),
    ...testimonials.docs.map((d) => d.get("image_id")),
    ...settingsMedia.map((key) => settings.get(key)),
  ].filter(Boolean));
}
