import { ServicesManager } from "@/components/admin/collections";
import { requireAdmin } from "@/lib/auth/admin";
import { ordered } from "@/lib/store";

export default async function ServicesPage() {
  const { db } = await requireAdmin();
  const services = await ordered(db, "services");
  return <ServicesManager rows={services.map(({ id, slug, icon, is_active, translations }) => ({ id, slug, icon, is_active, translations }))} />;
}
