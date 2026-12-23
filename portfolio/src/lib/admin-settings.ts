import "server-only";
import { requireAdmin } from "@/lib/auth/admin";
import { SETTINGS_SELECT } from "@/lib/content";
import { parseSiteText, type SiteText } from "@/lib/validations/settings";

/** The settings row as the owner, uncached, with texts parsed for both languages. */
export async function loadSettings() {
  const { db } = await requireAdmin();
  const { data, error } = await db.from("site_settings").select(SETTINGS_SELECT).single();
  if (error) throw new Error(error.message);
  const stored = data.content as Record<"en" | "ar", unknown>;
  const text = { en: parseSiteText(stored.en), ar: parseSiteText(stored.ar) };
  const only = <K extends keyof SiteText>(...keys: K[]) => {
    const take = (l: "en" | "ar") => Object.fromEntries(keys.map((k) => [k, text[l][k]]));
    return { en: take("en"), ar: take("ar") };
  };
  return { db, settings: data, only };
}
