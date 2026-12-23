// Creates (or appoints) the single administrator. Run: npm run create-admin
import { createInterface } from "node:readline/promises";
import { getAuth } from "firebase-admin/auth";
import { connect, fail } from "./firebase.mjs";

const { app, db } = await connect();

let email = process.env.ADMIN_EMAIL;
let password = process.env.ADMIN_PASSWORD;
if (!email || !password) {
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  email ||= (await rl.question("Admin e-mail: ")).trim();
  password ||= await rl.question("Password (12+ characters, shown as you type): ");
  rl.close();
}
if (password.length < 12) fail("Choose a password of at least 12 characters.");

let user;
try {
  user = await getAuth(app).createUser({ email, password, emailVerified: true });
} catch (error) {
  if (error.code !== "auth/email-already-exists") fail(`Could not create the user: ${error.message}`);
  // Someone else may have registered this address first. Setting the password takes the
  // account over and ends its sessions. It is also the way back in after a lost password.
  user = await getAuth(app).getUserByEmail(email);
  await getAuth(app).updateUser(user.uid, { password, emailVerified: true, disabled: false });
  await getAuth(app).revokeRefreshTokens(user.uid);
  console.log("That user already existed; its password is now the one you entered.");
}
// One document, so there is one administrator: appointing another replaces the previous one.
await db.collection("private").doc("owner").set({ uid: user.uid });
console.log(`Done. ${email} is now the only administrator. Sign in at /admin/login`);
