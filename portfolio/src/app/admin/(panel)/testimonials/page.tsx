import { TestimonialsManager } from "@/components/admin/collections";
import { translationsOf } from "@/lib/admin-forms";
import { requireAdmin } from "@/lib/auth/admin";
import { MEDIA_COLUMNS } from "@/lib/content";
import { mediaRefOf } from "@/lib/media-store";

export default async function TestimonialsPage() {
  const { db } = await requireAdmin();
  const { data, error } = await db.from("testimonials").select(`id, is_featured, is_visible, image:media_library(${MEDIA_COLUMNS}), testimonial_translations(*)`).order("sort_order");
  if (error) throw new Error(error.message);
  return (
    <TestimonialsManager
      rows={data.map(({ testimonial_translations, image, ...x }) => ({
        ...x,
        image: mediaRefOf(image),
        translations: translationsOf(testimonial_translations, { client_name: "", company: "", position: "", content: "" }),
      }))}
    />
  );
}
