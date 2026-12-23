import { PageTitle } from "@/components/admin/bits";
import { AboutForm } from "@/components/admin/settings-forms";
import { getAdminI18n } from "@/i18n/admin-server";
import { loadSettings } from "@/lib/admin-settings";
import { mediaRefOf } from "@/lib/media-store";

export default async function AboutSettingsPage() {
  const [{ settings: s, only }, { t }] = await Promise.all([loadSettings(), getAdminI18n()]);
  return (
    <>
      <PageTitle title={t("about")} />
      <AboutForm
        values={{
          availability: s.availability,
          profile_image: mediaRefOf(s.profile_image),
          cv_en: mediaRefOf(s.cv_en),
          cv_ar: mediaRefOf(s.cv_ar),
          content: only("about_introduction", "about_background", "about_philosophy", "about_expertise", "about_business", "process", "highlights", "availability_note"),
        }}
      />
    </>
  );
}
