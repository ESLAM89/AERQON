import { CategoriesManager } from "@/components/admin/collections";
import { requireAdmin } from "@/lib/auth/admin";
import { translationsOf } from "@/lib/admin-forms";

export default async function CategoriesPage() {
  const { db } = await requireAdmin();
  const { data, error } = await db.from("categories").select("id, slug, icon, is_active, category_translations(locale, name, description), projects(count)").order("sort_order");
  if (error) throw new Error(error.message);
  return (
    <CategoriesManager
      rows={data.map(({ category_translations, projects, ...c }) => ({
        values: { ...c, translations: translationsOf(category_translations, { name: "", description: "" }) },
        projects: projects[0]?.count ?? 0,
      }))}
    />
  );
}
