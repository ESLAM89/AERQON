import "server-only";
import { updateTag } from "next/cache";
import type { z } from "zod";
import { getAdmin } from "@/lib/auth/admin";
import { CONTENT_TAG } from "@/lib/supabase/public";

export type ErrorCode =
  | "unauthorized" | "invalid" | "server" | "slugTaken" | "duplicate" | "inUse" | "publishIncomplete"
  | "notFound" | "fileType" | "fileSize" | "upload" | "wrongPassword" | "weakPassword" | "rateLimited" | "credentials";
export type ActionResult<T = null> = { ok: true; data: T } | { ok: false; error: ErrorCode };

/** Throw from an action body to answer with a specific message. */
export class ActionError extends Error {
  constructor(readonly code: ErrorCode) {
    super(code);
  }
}

type DbError = { code?: string; message: string };
export function throwDb(error: DbError | null): void {
  if (!error) return;
  if (error.code === "23505") throw new ActionError(error.message.includes("slug") ? "slugTaken" : "duplicate");
  if (error.code === "23503" || error.message.includes("category_in_use")) throw new ActionError("inUse");
  if (error.message.includes("publish_incomplete")) throw new ActionError("publishIncomplete");
  if (error.code === "P0002" || error.code === "PGRST116") throw new ActionError("notFound");
  if (error.code === "42501") throw new ActionError("unauthorized");
  throw new Error(`${error.code ?? ""} ${error.message}`);
}

type Admin = NonNullable<Awaited<ReturnType<typeof getAdmin>>>;

/**
 * Every dashboard action runs through here: verify the owner, validate the input,
 * do the work as that user (row level security still applies), refresh the public site.
 */
export async function adminAction<S extends z.ZodType, T>(
  schema: S,
  input: unknown,
  work: (data: z.output<S>, admin: Admin) => Promise<T>,
  { refreshSite = true } = {},
): Promise<ActionResult<T>> {
  try {
    const admin = await getAdmin();
    if (!admin) return { ok: false, error: "unauthorized" };
    const parsed = schema.safeParse(input);
    if (!parsed.success) return { ok: false, error: "invalid" };
    const data = await work(parsed.data, admin);
    if (refreshSite) updateTag(CONTENT_TAG);
    return { ok: true, data };
  } catch (error) {
    if (error instanceof ActionError) return { ok: false, error: error.code };
    console.error("Admin action failed", error);
    return { ok: false, error: "server" };
  }
}
