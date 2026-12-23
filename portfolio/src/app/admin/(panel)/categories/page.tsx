import { CategoriesManager } from "@/components/admin/collections";
import { requireAdmin } from "@/lib/auth/admin";
import { ordered } from "@/lib/store";

export default async function CategoriesPage() {
  const { db } = await requireAdmin();
  const [categories, projects] = await Promise.all([ordered(db, "categories"), db.collection("projects").select("category_id").get()]);
  return (
    <CategoriesManager
      rows={categories.map(({ id, slug, icon, is_active, translations }) => ({
        values: { id, slug, icon, is_active, translations },
        projects: projects.docs.filter((d) => d.get("category_id") === id).length,
      }))}
    />
  );
}
