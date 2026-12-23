import { ServicesManager } from "@/components/admin/collections";
import { translationsOf } from "@/lib/admin-forms";
import { requireAdmin } from "@/lib/auth/admin";

export default async function ServicesPage() {
  const { db } = await requireAdmin();
  const { data, error } = await db.from("services").select("id, slug, icon, is_active, service_translations(*)").order("sort_order");
  if (error) throw new Error(error.message);
  return (
    <ServicesManager
      rows={data.map(({ service_translations, ...s }) => ({
        ...s,
        translations: translationsOf(service_translations, { title: "", description: "", features: [] as string[], target_clients: "", cta_label: "" }),
      }))}
    />
  );
}
