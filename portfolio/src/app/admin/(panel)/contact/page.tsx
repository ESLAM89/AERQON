import { PageTitle } from "@/components/admin/bits";
import { ContactSettingsForm } from "@/components/admin/settings-forms";
import { getAdminI18n } from "@/i18n/admin-server";
import { loadSettings } from "@/lib/admin-settings";
import { platforms } from "@/lib/validations/settings";

export default async function ContactSettingsPage() {
  const [{ settings: s }, { t }] = await Promise.all([loadSettings(), getAdminI18n()]);
  const links = Object.fromEntries(
    platforms.map((p) => [p, { url: s.links[p]?.url ?? "", is_visible: s.links[p]?.is_visible ?? true }]),
  );
  return (
    <>
      <PageTitle title={t("contact")} />
      <ContactSettingsForm values={{ contact_email: s.contact_email, whatsapp_number: s.whatsapp_number && `+${s.whatsapp_number}`, contact_form_enabled: s.contact_form_enabled, links }} />
    </>
  );
}
