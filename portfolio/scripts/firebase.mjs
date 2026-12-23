// Shared by the setup scripts: connects to the project in .env.local and refuses the wrong one.
import { cert, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { parseServiceAccount, usesEmulators } from "../src/lib/env.ts";

export const local = usesEmulators;
export const fail = (message) => {
  console.error(message);
  process.exit(1);
};

const own = new Set(["projects", "categories", "services", "skills", "testimonials", "media_library", "inquiries", "site", "private", "rate_limits"]);

export async function connect() {
  let account = null;
  if (!local) {
    try {
      account = parseServiceAccount(process.env.FIREBASE_SERVICE_ACCOUNT);
    } catch (error) {
      fail(error.message);
    }
    if (!account || !process.env.FIREBASE_STORAGE_BUCKET) fail("Set FIREBASE_SERVICE_ACCOUNT and FIREBASE_STORAGE_BUCKET in .env.local first.");
  }
  const projectId = account?.project_id ?? "demo-portfolio";
  const refuse = (why) => fail(`The project "${projectId}" already belongs to another application${why}.\nCreate a separate Firebase project for the portfolio. Nothing was changed.`);
  // Setup replaces the security rules of the whole project. In a project that already serves
  // another app (AERQON, for one) that would lock its users out, so stop before touching it.
  if (projectId === "aerqon-app") refuse("");
  const app = initializeApp({
    projectId,
    storageBucket: process.env.FIREBASE_STORAGE_BUCKET || "demo-portfolio.firebasestorage.app",
    ...(account && { credential: cert({ projectId, clientEmail: account.client_email, privateKey: account.private_key }) }),
  });
  const db = getFirestore(app);
  const foreign = (await db.listCollections()).map((c) => c.id).filter((id) => !own.has(id));
  if (foreign.length) refuse(` (it holds: ${foreign.slice(0, 5).join(", ")})`);
  console.log(`Project: ${projectId}${local ? " (local emulators)" : ""}`);
  return { app, db };
}
