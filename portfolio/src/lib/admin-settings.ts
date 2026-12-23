import "server-only";
import { requireAdmin } from "@/lib/auth/admin";
import { mediaRefOf } from "@/lib/media-store";
import { mediaByIds, readSettings } from "@/lib/store";
import { settingsMedia } from "@/types/content";
import { parseSiteText, type SiteText } from "@/lib/validations/settings";

/** The settings as the owner, uncached, with texts parsed for both languages. */
export async function loadSettings() {
  const { db } = await requireAdmin();
  const settings = await readSettings(db);
  const media = await mediaByIds(db, settingsMedia.map((key) => settings[key]));
  const file = (key: (typeof settingsMedia)[number]) => mediaRefOf(media.get(settings[key] ?? ""));
  const text = { en: parseSiteText(settings.content.en), ar: parseSiteText(settings.content.ar) };
  const only = <K extends keyof SiteText>(...keys: K[]) => {
    const take = (l: "en" | "ar") => Object.fromEntries(keys.map((k) => [k, text[l][k]]));
    return { en: take("en"), ar: take("ar") };
  };
  return { settings, file, only };
}
