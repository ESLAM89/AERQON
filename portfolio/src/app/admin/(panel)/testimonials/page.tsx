import { TestimonialsManager } from "@/components/admin/collections";
import { requireAdmin } from "@/lib/auth/admin";
import { mediaRefOf } from "@/lib/media-store";
import { mediaByIds, ordered } from "@/lib/store";

export default async function TestimonialsPage() {
  const { db } = await requireAdmin();
  const testimonials = await ordered(db, "testimonials");
  const media = await mediaByIds(db, testimonials.map((x) => x.image_id));
  return (
    <TestimonialsManager
      rows={testimonials.map(({ id, is_featured, is_visible, image_id, translations }) => ({ id, is_featured, is_visible, translations, image: mediaRefOf(media.get(image_id ?? "")) }))}
    />
  );
}
