import "server-only";
import { cache } from "react";
import { redirect } from "next/navigation";
import { sessionClient } from "@/lib/supabase/server";

/** The signed-in owner, or null. Asks Auth and the database, never the cookie alone. */
export const getAdmin = cache(async () => {
  const db = await sessionClient();
  const { data } = await db.auth.getUser();
  if (!data.user) return null;
  const { data: isAdmin } = await db.rpc("is_admin");
  return isAdmin ? { db, user: data.user } : null;
});

/** For admin pages: every page calls this for its database client, so none can skip the check. */
export async function requireAdmin() {
  const admin = await getAdmin();
  if (!admin) redirect("/admin/login");
  return admin;
}
