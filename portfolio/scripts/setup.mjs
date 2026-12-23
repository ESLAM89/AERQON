// Prepares an empty Firebase project: security rules, upload access, starting content.
// Safe to run again: content you have edited or deleted is left alone. Run: npm run setup
import { randomUUID } from "node:crypto";
import { readFile } from "node:fs/promises";
import { getSecurityRules } from "firebase-admin/security-rules";
import { getStorage } from "firebase-admin/storage";
import { connect, fail, local } from "./firebase.mjs";
import * as seed from "./seed-data.mjs";

const { app, db } = await connect();

if (!local) {
  const read = (name) => readFile(new URL(`../${name}`, import.meta.url), "utf8");
  try {
    await getSecurityRules(app).releaseFirestoreRulesetFromSource(await read("firestore.rules"));
    await getSecurityRules(app).releaseStorageRulesetFromSource(await read("storage.rules"));
    console.log("Security rules: published");
  } catch (error) {
    fail(`Security rules could not be published: ${error.message}\nCreate the Firestore database and Storage in the Firebase console first, then run this again.`);
  }
  try {
    // Lets the dashboard send files straight to storage. An upload still needs a one-time address from the server.
    await getStorage(app).bucket().setCorsConfiguration([{ origin: ["*"], method: ["PUT"], responseHeader: ["Content-Type"], maxAgeSeconds: 3600 }]);
    console.log("Uploads: allowed from the dashboard");
  } catch (error) {
    console.warn(`Uploads: could not change the bucket's CORS settings (${error.message}). Try an upload; if it fails, see the README.`);
  }
}

const now = new Date().toISOString();
const dates = { created_at: now, updated_at: now };

/** Fills a collection only while it is empty, so nothing the owner deleted comes back. */
async function fill(name, docs) {
  if (!(await db.collection(name).limit(1).get()).empty) return console.log(`${name}: kept as it is`);
  const batch = db.batch();
  docs.forEach((doc, i) => batch.create(db.collection(name).doc(randomUUID()), { ...doc, sort_order: i + 1, ...dates }));
  await batch.commit();
  console.log(`${name}: added ${docs.length}`);
}

const settings = db.collection("site").doc("settings");
if ((await settings.get()).exists) console.log("settings: kept as they are");
else {
  await settings.create({ content: seed.siteText, updated_at: now });
  console.log("settings: added");
}

await fill("categories", seed.categories.map((c) => ({ ...c, is_active: true })));
const categoryIds = Object.fromEntries((await db.collection("categories").get()).docs.map((d) => [d.get("slug"), d.id]));
const text = ({ title, short_description, body }) => ({
  title, short_description, content: [{ type: "paragraph", text: body }], problem: "", solution: "", features: [],
  responsibilities: [], process: [], challenges: [], duration: "", seo_title: "", seo_description: "",
});
await fill("projects", seed.projects.map(({ category, translations, ...p }) => ({
  ...p, category_id: categoryIds[category] ?? "", publication: "draft", published_at: null, is_featured: false, client_name: "",
  live_url: "", google_play_url: "", app_store_url: "", github_url: "", images: [],
  translations: { en: text(translations.en), ar: text(translations.ar) },
})));
const service = (t) => ({ ...t, cta_label: "" });
await fill("services", seed.services.map((s) => ({ ...s, is_active: true, translations: { en: service(s.translations.en), ar: service(s.translations.ar) } })));
await fill("skills", seed.skills.map((s) => ({ ...s, logo_id: null, is_visible: true })));

console.log("Done. Next: npm run create-admin");
