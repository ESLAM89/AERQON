import { PageTitle } from "@/components/admin/bits";
import { PasswordForm, SiteForm } from "@/components/admin/settings-forms";
import { getAdminI18n } from "@/i18n/admin-server";
import { loadSettings } from "@/lib/admin-settings";
import { mediaRefOf } from "@/lib/media-store";

export default async function SettingsPage() {
  const [{ settings: s, only }, { t }] = await Promise.all([loadSettings(), getAdminI18n()]);
  return (
    <>
      <PageTitle title={t("settings")} />
      <SiteForm
        values={{
          default_locale: s.default_locale,
          enabled_locales: s.enabled_locales,
          primary_color: s.primary_color,
          secondary_color: s.secondary_color,
          accent_color: s.accent_color,
          logo: mediaRefOf(s.logo),
          favicon: mediaRefOf(s.favicon),
          og_image: mediaRefOf(s.og_image),
          ga_id: s.ga_id,
          maintenance_mode: s.maintenance_mode,
          content: only("site_name", "professional_title", "tagline", "hero_headline", "hero_description", "home_intro", "seo_title", "seo_description", "footer_text", "maintenance_message"),
        }}
      />
      <PasswordForm />
    </>
  );
}
