import { AdminShell } from "@/components/admin/shell";
import { requireAdmin } from "@/lib/auth/admin";

export default async function PanelLayout({ children }: { children: React.ReactNode }) {
  const { db, user } = await requireAdmin();
  const { count } = await db.from("inquiries").select("id", { count: "exact", head: true }).eq("is_read", false);
  return <AdminShell email={user.email ?? ""} unread={count ?? 0}>{children}</AdminShell>;
}
