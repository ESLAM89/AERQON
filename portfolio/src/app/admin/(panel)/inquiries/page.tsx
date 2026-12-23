import { ChevronDown, Download } from "lucide-react";
import Link from "next/link";
import { EmptyState, LocalTime, PageTitle } from "@/components/admin/bits";
import { Badge, type Tone } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input, Label, Select } from "@/components/ui/input";
import { getDictionary } from "@/i18n";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { countryName, countryOptions } from "@/lib/countries";
import { inquiryQuery, readInquiryFilters } from "@/lib/inquiry-query";
import { inquiryStatuses, projectTypes, type InquiryStatus } from "@/lib/validations/inquiry";

const PAGE = 20;
const tone: Record<InquiryStatus, Tone> = { new: "brand", contacted: "neutral", meeting_scheduled: "neutral", proposal_sent: "neutral", negotiation: "warning", won: "success", lost: "danger" };

export default async function InquiriesPage({ searchParams }: PageProps<"/admin/inquiries">) {
  const { db } = await requireAdmin();
  const [{ locale, t }, query] = await Promise.all([getAdminI18n(), searchParams]);
  const filters = readInquiryFilters((key) => query[key]);
  const page = Math.max(1, Number.parseInt(String(query.page ?? ""), 10) || 1);
  const { data, count, error } = await inquiryQuery(db, filters).range((page - 1) * PAGE, page * PAGE - 1);
  if (error && error.code !== "PGRST103") throw new Error(error.message);
  const rows = data ?? [];
  const types = getDictionary(locale).contact.types as Record<string, string>;
  const active = Object.fromEntries(Object.entries(filters).filter(([, v]) => v));
  const filtered = Object.keys(active).length > 0;
  const pages = Math.max(1, Math.ceil((count ?? 0) / PAGE));
  const link = (n: number) => `?${new URLSearchParams({ ...active, page: String(n) })}`;
  const countries = countryOptions(locale);

  return (
    <>
      <PageTitle title={t("inquiries")}>
        {rows.length > 0 && <Button asChild variant="outline"><a href={`/admin/inquiries/export?${new URLSearchParams(active)}`} download><Download />{t("exportCsv")}</a></Button>}
      </PageTitle>
      <form role="search" className="mb-5 rounded-card border bg-surface p-4">
        <Input type="search" name="q" defaultValue={filters.q} placeholder={t("search")} aria-label={t("search")} />
        <details className="group mt-3" open={filtered && Object.keys(active).some((k) => k !== "q")}>
          <summary className="flex min-h-9 w-fit items-center rounded text-sm font-medium text-muted hover:text-ink"><ChevronDown className="me-1.5 size-4 transition-transform group-open:rotate-180" />{t("filters")}</summary>
          <div className="mt-2 grid grid-cols-2 gap-3 lg:grid-cols-5">
            <div><Label htmlFor="f-status" className="mb-1.5">{t("status")}</Label><Select id="f-status" name="status" defaultValue={filters.status}><option value="">{t("all")}</option>{inquiryStatuses.map((s) => <option key={s} value={s}>{t(s)}</option>)}</Select></div>
            <div><Label htmlFor="f-type" className="mb-1.5">{t("projectType")}</Label><Select id="f-type" name="type" defaultValue={filters.type}><option value="">{t("all")}</option>{projectTypes.map((s) => <option key={s} value={s}>{types[s]}</option>)}</Select></div>
            <div className="max-lg:col-span-2"><Label htmlFor="f-country" className="mb-1.5">{t("country")}</Label><Select id="f-country" name="country" defaultValue={filters.country}><option value="">{t("all")}</option>{[...countries.first, ...countries.rest].map((c) => <option key={c.code} value={c.code}>{c.name}</option>)}</Select></div>
            <div><Label htmlFor="f-from" className="mb-1.5">{t("from")}</Label><Input id="f-from" type="date" name="from" defaultValue={filters.from} /></div>
            <div><Label htmlFor="f-to" className="mb-1.5">{t("to")}</Label><Input id="f-to" type="date" name="to" defaultValue={filters.to} /></div>
          </div>
        </details>
        <div className="mt-3 flex items-center gap-2">
          <Button type="submit" size="sm">{t("apply")}</Button>
          {filtered && <Button asChild variant="ghost" size="sm"><Link href="/admin/inquiries">{t("clear")}</Link></Button>}
          <span className="ms-auto text-sm text-muted">{t("results", { n: count ?? 0 })}</span>
        </div>
      </form>

      {rows.length === 0 ? <EmptyState>{t(filtered ? "noMatches" : "noInquiriesYet")}</EmptyState> : (
        <ul className="divide-y rounded-card border bg-surface">
          {rows.map((i) => (
            <li key={i.id}>
              <Link href={`/admin/inquiries/${i.id}`} className="grid gap-x-5 gap-y-1 p-4 transition-colors first:rounded-t-card hover:bg-canvas md:grid-cols-[1.4fr_1fr_1fr_auto] md:items-center">
                <span className="flex min-w-0 items-center gap-2.5">
                  <span role={i.is_read ? undefined : "img"} aria-label={i.is_read ? undefined : t("unreadLabel")} className={`size-2 shrink-0 rounded-full ${i.is_read ? "" : "bg-brand"}`} />
                  <span className="min-w-0"><bdi className={`block truncate ${i.is_read ? "font-medium" : "font-bold"}`}>{i.name}</bdi>{i.company && <bdi className="block truncate text-sm text-muted">{i.company}</bdi>}</span>
                </span>
                <span className="text-sm text-muted max-md:ps-4.5">{types[i.project_type] ?? i.project_type}</span>
                <span className="text-sm text-muted max-md:ps-4.5">{countryName(i.country, locale)}, <LocalTime value={i.created_at} /></span>
                <span className="max-md:ps-4.5"><Badge tone={tone[i.status]}>{t(i.status)}</Badge></span>
              </Link>
            </li>
          ))}
        </ul>
      )}
      {pages > 1 && (
        <nav className="mt-6 flex items-center justify-between gap-3">
          {page > 1 ? <Button asChild variant="outline"><Link href={link(page - 1)}>{t("previous")}</Link></Button> : <span />}
          <span className="text-sm text-muted">{t("page", { n: page, total: pages })}</span>
          {page < pages ? <Button asChild variant="outline"><Link href={link(page + 1)}>{t("next")}</Link></Button> : <span />}
        </nav>
      )}
    </>
  );
}
