// Tries to get around the website and use Firebase directly, the way an attacker would:
// with nothing but the public addresses, and with an account of their own.
// Runs against local emulators only: npm run test:security
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";

const { FIRESTORE_EMULATOR_HOST, FIREBASE_AUTH_EMULATOR_HOST, FIREBASE_STORAGE_EMULATOR_HOST } = process.env;
assert.match(FIRESTORE_EMULATOR_HOST ?? "", /^(127\.0\.0\.1|localhost)/, "refusing to run against a hosted project");
const bucket = "demo-portfolio.firebasestorage.app";
initializeApp({ projectId: "demo-portfolio", storageBucket: bucket });
const db = getFirestore();
const documents = `http://${FIRESTORE_EMULATOR_HOST}/v1/projects/demo-portfolio/databases/(default)/documents`;
const objects = `http://${FIREBASE_STORAGE_EMULATOR_HOST}/v0/b/${bucket}/o`;
const tag = Date.now().toString(36);
const file = `media/projects/security-${tag}.png`;
const tokens: Record<string, string> = { visitor: "" };
const accounts: string[] = [];

async function account(who: string, claims: object) {
  const email = `${who}-${tag}@example.com`;
  const res = await fetch(`http://${FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=x`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password: "a-long-password-1", returnSecureToken: true }),
  });
  const { localId } = await res.json();
  accounts.push(localId);
  await getAuth().setCustomUserClaims(localId, claims);
  const again = await fetch(`http://${FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=x`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password: "a-long-password-1", returnSecureToken: true }),
  });
  tokens[who] = (await again.json()).idToken;
}
const as = (who: string) => ({ "Content-Type": "application/json", ...(tokens[who] && { Authorization: `Bearer ${tokens[who]}` }) });

before(async () => {
  await account("stranger", { admin: true, owner: true, role: "admin" });
  await db.collection("inquiries").doc(`t-${tag}`).set({ name: "Private person", is_read: true, created_at: "2000-01-01", status: "lost" });
  await getStorage().bucket().file(file).save(Buffer.from([0x89, 0x50, 0x4e, 0x47]), { contentType: "image/png", resumable: false });
});
after(async () => {
  await db.collection("inquiries").doc(`t-${tag}`).delete();
  await getStorage().bucket().file(file).delete({ ignoreNotFound: true });
  await getAuth().deleteUsers(accounts);
});

for (const who of ["visitor", "stranger"]) {
  test(`${who}: cannot read any collection`, async () => {
    for (const path of ["inquiries", `inquiries/t-${tag}`, `inquiries/t-${tag}/notes`, "projects", "site/settings", "private/owner", "rate_limits", "media_library"]) {
      const res = await fetch(`${documents}/${path}`, { headers: as(who) });
      assert.equal(res.status, 403, path);
    }
    const query = { structuredQuery: { from: [{ collectionId: "inquiries", allDescendants: true }] } };
    assert.equal((await fetch(`${documents}:runQuery`, { method: "POST", headers: as(who), body: JSON.stringify(query) })).status, 403);
  });

  test(`${who}: cannot write, or make itself the owner`, async () => {
    const uid = { fields: { uid: { stringValue: accounts[0] } } };
    const before = (await db.collection("private").doc("owner").get()).data();
    for (const path of ["private/owner", "site/settings", "projects/x", `inquiries/t-${tag}`])
      assert.equal((await fetch(`${documents}/${path}`, { method: "PATCH", headers: as(who), body: JSON.stringify(uid) })).status, 403, path);
    for (const path of ["inquiries", "projects", "testimonials"])
      assert.equal((await fetch(`${documents}/${path}`, { method: "POST", headers: as(who), body: JSON.stringify(uid) })).status, 403, path);
    assert.equal((await fetch(`${documents}/inquiries/t-${tag}`, { method: "DELETE", headers: as(who) })).status, 403);
    assert.deepEqual((await db.collection("private").doc("owner").get()).data(), before);
  });

  test(`${who}: opens a file by its address, but cannot list, upload, replace or delete`, async () => {
    const at = `${objects}/${encodeURIComponent(file)}`;
    assert.equal((await fetch(`${at}?alt=media`)).status, 200);
    assert.equal((await fetch(`${objects}?prefix=media/`, { headers: as(who) })).status, 403);
    for (const name of [`media/projects/new-${tag}.png`, file, `documents/x-${tag}.pdf`])
      assert.equal((await fetch(`${objects}?name=${encodeURIComponent(name)}`, { method: "POST", headers: { ...as(who), "Content-Type": "image/png" }, body: "x" })).status, 403, name);
    assert.equal((await fetch(at, { method: "DELETE", headers: as(who) })).status, 403);
    assert.equal((await getStorage().bucket().file(file).exists())[0], true);
  });
}
