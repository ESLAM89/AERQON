import "server-only";
import { cookies } from "next/headers";
import { adminT } from "./admin";
import { ADMIN_LOCALE_COOKIE, type Locale } from "./config";

export async function getAdminLocale(): Promise<Locale> {
  return (await cookies()).get(ADMIN_LOCALE_COOKIE)?.value === "ar" ? "ar" : "en";
}
export async function getAdminI18n() {
  const locale = await getAdminLocale();
  return { locale, t: adminT(locale) };
}
