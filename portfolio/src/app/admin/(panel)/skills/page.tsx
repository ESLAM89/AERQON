import { SkillsManager } from "@/components/admin/collections";
import { requireAdmin } from "@/lib/auth/admin";
import { mediaRefOf } from "@/lib/media-store";
import { mediaByIds, ordered } from "@/lib/store";

export default async function SkillsPage() {
  const { db } = await requireAdmin();
  const skills = await ordered(db, "skills");
  const media = await mediaByIds(db, skills.map((s) => s.logo_id));
  return (
    <SkillsManager
      rows={skills.map(({ id, name, name_ar, icon, category, is_visible, logo_id }) => ({ id, name, name_ar, icon, category, is_visible, logo: mediaRefOf(media.get(logo_id ?? "")) }))}
    />
  );
}
