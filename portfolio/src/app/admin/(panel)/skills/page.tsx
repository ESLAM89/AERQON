import { SkillsManager } from "@/components/admin/collections";
import { requireAdmin } from "@/lib/auth/admin";
import { MEDIA_COLUMNS } from "@/lib/content";
import { mediaRefOf } from "@/lib/media-store";

export default async function SkillsPage() {
  const { db } = await requireAdmin();
  const { data, error } = await db.from("skills").select(`id, name, name_ar, icon, category, is_visible, logo:media_library(${MEDIA_COLUMNS})`).order("sort_order");
  if (error) throw new Error(error.message);
  return <SkillsManager rows={data.map((s) => ({ ...s, logo: mediaRefOf(s.logo) }))} />;
}
