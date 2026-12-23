import Link from "next/link";
import { LocalTime, PageTitle } from "@/components/admin/bits";
import { MonthlyChart, SiteStatus, StatusChart } from "@/components/admin/overview";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { inquiryStatuses, type InquiryStatus } from "@/lib/validations/inquiry";

type Stats = {
  projects: number; published: number; drafts: number; inquiries: number; unread: number; services: number;
  monthly_inquiries: { month: string; count: number }[]; monthly_published: { month: string; count: number }[];
  by_status: Record<InquiryStatus, number>;
};

export default async function OverviewPage() {
  const { db } = await requireAdmin();
  const { t } = await getAdminI18n();
  const [stats, settings, recent] = await Promise.all([
    db.rpc("dashboard_stats"),
    db.from("site_settings").select("maintenance_mode, availability").single(),
    db.from("inquiries").select("id, name, company, is_read, created_at").order("created_at", { ascending: false }).limit(5),
  ]);
  const error = stats.error ?? settings.error ?? recent.error;
  if (error) throw new Error(error.message);
  const s = stats.data as unknown as Stats;
  const tiles = [
    { label: t("totalProjects"), value: s.projects, href: "/admin/projects" },
    { label: t("published"), value: s.published, href: "/admin/projects?state=published" },
    { label: t("drafts"), value: s.drafts, href: "/admin/projects?state=draft" },
    { label: t("totalInquiries"), value: s.inquiries, href: "/admin/inquiries" },
    { label: t("unread"), value: s.unread, href: "/admin/inquiries" },
    { label: t("activeServices"), value: s.services, href: "/admin/services" },
  ];
  return (
    <>
      <PageTitle title={t("overview")} />
      <ul className="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-6">
        {tiles.map((tile) => (
          <li key={tile.label}>
            <Link href={tile.href} className="flex h-full flex-col justify-between rounded-card border bg-surface p-4 transition-colors hover:border-brand/50">
              <span className="text-sm text-muted">{tile.label}</span>
              <span className="mt-2 text-3xl font-semibold">{tile.value}</span>
            </Link>
          </li>
        ))}
      </ul>
      <div className="mt-5 grid gap-5 lg:grid-cols-2">
        <MonthlyChart title={t("chartInquiries")} empty={t("noInquiriesYet")} data={s.monthly_inquiries} />
        <MonthlyChart title={t("chartPublished")} empty={t("noPublishedYet")} data={s.monthly_published} />
        <StatusChart data={inquiryStatuses.map((status) => ({ status, label: t(status), count: s.by_status[status] ?? 0 }))} />
        <SiteStatus maintenance={settings.data!.maintenance_mode} availability={settings.data!.availability} />
        {recent.data!.length > 0 && (
          <section className="rounded-card border bg-surface p-5 lg:col-span-2">
            <h2 className="font-semibold">{t("recentInquiries")}</h2>
            <ul className="mt-2 divide-y">
              {recent.data!.map((i) => (
                <li key={i.id}>
                  <Link href={`/admin/inquiries/${i.id}`} className="flex min-h-12 items-center gap-3 py-2 hover:text-brand">
                    <span aria-label={i.is_read ? undefined : t("unreadLabel")} className={i.is_read ? "size-2" : "size-2 rounded-full bg-brand"} role={i.is_read ? undefined : "img"} />
                    <span className="min-w-0 flex-1 truncate"><bdi className="font-medium">{i.name}</bdi>{i.company && <bdi className="ms-2 text-muted">{i.company}</bdi>}</span>
                    <span className="text-sm text-muted"><LocalTime value={i.created_at} /></span>
                  </Link>
                </li>
              ))}
            </ul>
          </section>
        )}
      </div>
    </>
  );
}
