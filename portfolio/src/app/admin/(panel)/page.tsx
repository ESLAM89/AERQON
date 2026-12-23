import type { Firestore, Query } from "firebase-admin/firestore";
import Link from "next/link";
import { LocalTime, PageTitle } from "@/components/admin/bits";
import { MonthlyChart, SiteStatus, StatusChart } from "@/components/admin/overview";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { readSettings, rowOf } from "@/lib/store";
import { inquiryStatuses } from "@/lib/validations/inquiry";
import type { InquiryDoc } from "@/types/content";

/** Every number is counted from what is stored. */
async function readStats(db: Firestore) {
  const today = new Date();
  const months = Array.from({ length: 12 }, (_, i) => new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth() - 11 + i, 1)).toISOString().slice(0, 7));
  const inquiries = db.collection("inquiries");
  const count = async (query: Query) => (await query.count().get()).data().count;
  const perMonth = (dates: (string | null)[]) => months.map((month) => ({ month, count: dates.filter((d) => d?.startsWith(month)).length }));
  const [projects, total, unread, services, recent, latest, ...byStatus] = await Promise.all([
    db.collection("projects").select("publication", "published_at").get(),
    count(inquiries),
    count(inquiries.where("is_read", "==", false)),
    count(db.collection("services").where("is_active", "==", true)),
    inquiries.where("created_at", ">=", months[0]).select("created_at").get(),
    inquiries.orderBy("created_at", "desc").limit(5).get(),
    ...inquiryStatuses.map((status) => count(inquiries.where("status", "==", status))),
  ]);
  const withState = (state: string) => projects.docs.filter((d) => d.get("publication") === state).length;
  return {
    projects: projects.size, published: withState("published"), drafts: withState("draft"), inquiries: total, unread, services,
    monthlyInquiries: perMonth(recent.docs.map((d) => d.get("created_at"))),
    monthlyPublished: perMonth(projects.docs.map((d) => d.get("published_at"))),
    byStatus: inquiryStatuses.map((status, i) => ({ status, count: byStatus[i] })),
    latest: latest.docs.map((d) => rowOf<InquiryDoc>(d)!),
  };
}

export default async function OverviewPage() {
  const { db } = await requireAdmin();
  const [{ t }, s, settings] = await Promise.all([getAdminI18n(), readStats(db), readSettings(db)]);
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
        <MonthlyChart title={t("chartInquiries")} empty={t("noInquiriesYet")} data={s.monthlyInquiries} />
        <MonthlyChart title={t("chartPublished")} empty={t("noPublishedYet")} data={s.monthlyPublished} />
        <StatusChart data={s.byStatus.map((b) => ({ ...b, label: t(b.status) }))} />
        <SiteStatus maintenance={settings.maintenance_mode} availability={settings.availability} />
        {s.latest.length > 0 && (
          <section className="rounded-card border bg-surface p-5 lg:col-span-2">
            <h2 className="font-semibold">{t("recentInquiries")}</h2>
            <ul className="mt-2 divide-y">
              {s.latest.map((i) => (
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
