import "server-only";
import { updateTag } from "next/cache";
import type { z } from "zod";
import { getAdmin, type Admin } from "@/lib/auth/admin";
import { CONTENT_TAG } from "@/lib/firebase";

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

const NOT_FOUND = 5; // gRPC status: an update or delete of a document that is gone.

/**
 * Every dashboard action runs through here: verify the owner, validate the input,
 * do the work, refresh the public site. The database client has full access, so this
 * check is the authorization: never use firestore() in an action outside of it.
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
    if ((error as { code?: unknown })?.code === NOT_FOUND) return { ok: false, error: "notFound" };
    console.error("Admin action failed", error);
    return { ok: false, error: "server" };
  }
}
