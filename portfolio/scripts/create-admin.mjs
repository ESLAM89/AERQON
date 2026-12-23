// Creates (or appoints) the single administrator. Run: npm run create-admin
// Reads NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SECRET_KEY from .env.local.
import { createInterface } from "node:readline/promises";
import { createClient } from "@supabase/supabase-js";

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const secret = process.env.SUPABASE_SECRET_KEY;
if (!url || !secret) {
  console.error("Set NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SECRET_KEY in .env.local first.");
  process.exit(1);
}

let email = process.env.ADMIN_EMAIL;
let password = process.env.ADMIN_PASSWORD;
if (!email || !password) {
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  email ||= (await rl.question("Admin e-mail: ")).trim();
  password ||= await rl.question("Password (12+ characters, shown as you type): ");
  rl.close();
}
if (password.length < 12) {
  console.error("Choose a password of at least 12 characters.");
  process.exit(1);
}

const db = createClient(url, secret, { auth: { persistSession: false } });
const created = await db.auth.admin.createUser({ email, password, email_confirm: true });
if (created.error && created.error.code !== "email_exists") {
  console.error("Could not create the user:", created.error.message);
  process.exit(1);
}
if (created.error) console.log("That user already exists; keeping its current password.");

const { error } = await db.rpc("set_owner", { owner_email: email });
if (error) {
  console.error("Could not appoint the administrator:", error.message);
  process.exit(1);
}
console.log(`Done. ${email} is now the only administrator. Sign in at /admin/login`);
