import "server-only";
import { cache } from "react";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { auth, firestore } from "@/lib/firebase";
import { SESSION_COOKIE } from "./session-cookie";

/** The one administrator's user ID. Written by `npm run create-admin`, or by hand in the Firebase console. */
export async function isOwner(uid: string) {
  const owner = await firestore().collection("private").doc("owner").get();
  return Boolean(uid) && owner.get("uid") === uid;
}

/** The signed-in owner, or null. Asks Firebase on every request, never the cookie alone. */
export const getAdmin = cache(async () => {
  const session = (await cookies()).get(SESSION_COOKIE)?.value;
  if (!session) return null;
  let claims;
  try {
    // `true` also refuses sessions from before a password change, and disabled accounts.
    claims = await auth().verifySessionCookie(session, true);
  } catch (error) {
    const code = (error as { code?: string }).code ?? "";
    // Expired, revoked or forged. Anything else is an outage and must not look like a sign-out.
    if (/^auth\/(session-cookie-|argument-error|user-disabled|user-not-found|invalid-session-cookie)/.test(code)) return null;
    throw error;
  }
  return (await isOwner(claims.uid)) ? { db: firestore(), user: { id: claims.uid, email: claims.email ?? "" } } : null;
});
export type Admin = NonNullable<Awaited<ReturnType<typeof getAdmin>>>;

/** For admin pages: every page calls this for its database client, so none can skip the check. */
export async function requireAdmin() {
  const admin = await getAdmin();
  if (!admin) redirect("/admin/login");
  return admin;
}
