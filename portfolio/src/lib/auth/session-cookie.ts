export const SESSION_COOKIE = "admin_session";
/** Firebase allows two weeks at most; after that the owner signs in again. */
export const SESSION_SECONDS = 14 * 24 * 60 * 60;
export const sessionOptions = {
  httpOnly: true,
  secure: process.env.NODE_ENV === "production",
  sameSite: "lax",
  path: "/admin",
} as const;
