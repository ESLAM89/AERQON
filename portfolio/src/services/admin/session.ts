"use server";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { z } from "zod";
import { ActionError, adminAction, type ActionResult } from "@/lib/auth/action";
import { isOwner } from "@/lib/auth/admin";
import { SESSION_COOKIE, SESSION_SECONDS, sessionOptions } from "@/lib/auth/session-cookie";
import { auth, verifyPassword } from "@/lib/firebase";
import { withinLimit } from "@/lib/rate-limit";

const credentials = z.object({ email: z.email(), password: z.string().min(1).max(200) });

async function startSession(idToken: string) {
  const session = await auth().createSessionCookie(idToken, { expiresIn: SESSION_SECONDS * 1000 });
  (await cookies()).set(SESSION_COOKIE, session, { ...sessionOptions, maxAge: SESSION_SECONDS });
}

export async function signIn(input: { email: string; password: string }): Promise<ActionResult> {
  const parsed = credentials.safeParse(input);
  if (!parsed.success) return { ok: false, error: "credentials" };
  try {
    if (!(await withinLimit("login", 10, 900))) return { ok: false, error: "rateLimited" };
    const check = await verifyPassword(parsed.data.email, parsed.data.password);
    if (!check.ok) return { ok: false, error: check.reason };
    // Same answer as a wrong password: say nothing about which accounts exist.
    if (!(await isOwner(check.uid))) return { ok: false, error: "credentials" };
    await startSession(check.idToken);
  } catch (error) {
    console.error("signIn failed", error);
    return { ok: false, error: "server" };
  }
  redirect("/admin");
}

export async function signOut() {
  (await cookies()).set(SESSION_COOKIE, "", { ...sessionOptions, maxAge: 0 });
  redirect("/admin/login");
}

export async function changePassword(input: { current: string; next: string }) {
  return adminAction(
    z.object({ current: z.string().min(1).max(200), next: z.string().min(12).max(200) }),
    input,
    async ({ current, next }, { user }) => {
      if (!(await withinLimit("password", 10, 900))) throw new ActionError("rateLimited");
      const check = await verifyPassword(user.email, current);
      if (!check.ok) throw new ActionError(check.reason === "credentials" ? "wrongPassword" : check.reason);
      if (current === next) throw new ActionError("weakPassword");
      await auth().updateUser(user.id, { password: next });
      // That ended every session, on every device. Start a new one on this device.
      await auth().revokeRefreshTokens(user.id);
      const again = await verifyPassword(user.email, next);
      if (again.ok) await startSession(again.idToken);
      return null;
    },
    { refreshSite: false },
  );
}
