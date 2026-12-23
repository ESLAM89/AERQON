import { AdminShell } from "@/components/admin/shell";
import { requireAdmin } from "@/lib/auth/admin";

export default async function PanelLayout({ children }: { children: React.ReactNode }) {
  const { db, user } = await requireAdmin();
  const unread = await db.collection("inquiries").where("is_read", "==", false).count().get();
  return <AdminShell email={user.email} unread={unread.data().count}>{children}</AdminShell>;
}
