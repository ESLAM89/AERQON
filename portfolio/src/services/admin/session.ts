"use server";
import { createClient } from "@supabase/supabase-js";
import { redirect } from "next/navigation";
import { z } from "zod";
import { ActionError, adminAction, type ActionResult } from "@/lib/auth/action";
import { supabaseKey, supabaseUrl } from "@/lib/env";
import { withinLimit } from "@/lib/rate-limit";
import { sessionClient } from "@/lib/supabase/server";

const credentials = z.object({ email: z.email(), password: z.string().min(1).max(200) });

export async function signIn(input: { email: string; password: string }): Promise<ActionResult> {
  const parsed = credentials.safeParse(input);
  if (!parsed.success) return { ok: false, error: "credentials" };
  try {
    if (!(await withinLimit("login", 10, 900))) return { ok: false, error: "rateLimited" };
    const db = await sessionClient();
    const { error } = await db.auth.signInWithPassword(parsed.data);
    if (error) return { ok: false, error: "credentials" };
    const { data: isAdmin } = await db.rpc("is_admin");
    if (!isAdmin) {
      // Same answer as a wrong password: say nothing about which accounts exist.
      await db.auth.signOut();
      return { ok: false, error: "credentials" };
    }
  } catch (error) {
    console.error("signIn failed", error);
    return { ok: false, error: "server" };
  }
  redirect("/admin");
}

export async function signOut() {
  const db = await sessionClient();
  await db.auth.signOut();
  redirect("/admin/login");
}

export async function changePassword(input: { current: string; next: string }) {
  return adminAction(
    z.object({ current: z.string().min(1).max(200), next: z.string().min(12).max(200) }),
    input,
    async ({ current, next }, { db, user }) => {
      if (!(await withinLimit("password", 10, 900))) throw new ActionError("rateLimited");
      // A throwaway client checks the current password without touching this session.
      const probe = createClient(supabaseUrl, supabaseKey, { auth: { persistSession: false } });
      const check = await probe.auth.signInWithPassword({ email: user.email!, password: current });
      if (check.error) throw new ActionError("wrongPassword");
      await probe.auth.signOut({ scope: "local" });
      const { error } = await db.auth.updateUser({ password: next });
      if (error) throw error.code === "weak_password" || error.code === "same_password" ? new ActionError("weakPassword") : error;
      return null;
    },
    { refreshSite: false },
  );
}
