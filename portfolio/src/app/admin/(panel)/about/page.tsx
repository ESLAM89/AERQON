import { PageTitle } from "@/components/admin/bits";
import { AboutForm } from "@/components/admin/settings-forms";
import { getAdminI18n } from "@/i18n/admin-server";
import { loadSettings } from "@/lib/admin-settings";

export default async function AboutSettingsPage() {
  const [{ settings: s, file, only }, { t }] = await Promise.all([loadSettings(), getAdminI18n()]);
  return (
    <>
      <PageTitle title={t("about")} />
      <AboutForm
        values={{
          availability: s.availability,
          profile_image: file("profile_image_id"),
          cv_en: file("cv_en_id"),
          cv_ar: file("cv_ar_id"),
          content: only("about_introduction", "about_background", "about_philosophy", "about_expertise", "about_business", "process", "highlights", "availability_note"),
        }}
      />
    </>
  );
}
