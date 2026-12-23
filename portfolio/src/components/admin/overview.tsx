"use client";
import { useState } from "react";
import { Label, Select } from "@/components/ui/input";
import { Switch } from "@/components/ui/switch";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import { intl } from "@/i18n/config";
import { availabilities, type Availability } from "@/lib/validations/settings";
import { cn } from "@/lib/utils";
import { setSiteStatus } from "@/services/admin/content";

type Point = { label: string; long: string; count: number };

function DataTable({ rows, first }: { rows: Point[]; first: string }) {
  const { t } = useAdminI18n();
  return (
    <details className="mt-4 text-sm">
      <summary className="w-fit rounded py-1 text-muted hover:text-ink">{t("showTable")}</summary>
      <table className="mt-2 w-full">
        <thead><tr className="border-b text-muted"><th scope="col" className="py-1.5 text-start font-medium">{first}</th><th scope="col" className="text-end font-medium">{t("count")}</th></tr></thead>
        <tbody>{rows.map((r) => <tr key={r.long} className="border-b last:border-0"><td className="py-1.5">{r.long}</td><td className="text-end tabular-nums">{r.count}</td></tr>)}</tbody>
      </table>
    </details>
  );
}

/** One series over twelve months, so one colour and no legend. */
export function MonthlyChart({ title, empty, data }: { title: string; empty: string; data: { month: string; count: number }[] }) {
  const { t, locale } = useAdminI18n();
  const [hover, setHover] = useState<number | null>(null);
  const format = (month: string, options: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat(intl(locale), { ...options, timeZone: "UTC" }).format(new Date(`${month}-01T00:00:00Z`));
  const points = data.map((d) => ({ label: format(d.month, { month: "short" }), long: format(d.month, { month: "long", year: "numeric" }), count: d.count }));
  const max = Math.max(...points.map((p) => p.count));
  // Whole-number gridlines: nobody receives half an inquiry.
  const step = Math.max(1, Math.ceil(max / 4));
  const top = step * Math.max(1, Math.ceil(max / step));
  const ticks = Array.from({ length: top / step + 1 }, (_, i) => i * step).reverse();
  return (
    <section className="rounded-card border bg-surface p-5">
      <h2 className="font-semibold">{title}</h2>
      <p className="text-sm text-muted">{t("last12")}</p>
      {max === 0 ? <p className="grid h-48 place-items-center text-center text-sm text-muted">{empty}</p> : (
        <>
          <div className="relative mt-5 h-48" onPointerLeave={() => setHover(null)}>
            {ticks.map((tick) => (
              <div key={tick} className="absolute inset-x-0 flex items-center gap-2" style={{ bottom: `calc(1.5rem + ${tick / top} * (100% - 2rem))`, transform: "translateY(50%)" }}>
                <span className="w-5 text-end text-xs text-muted tabular-nums">{tick}</span><span className={cn("h-px flex-1", tick === 0 ? "bg-muted/50" : "bg-line")} />
              </div>
            ))}
            <div className="absolute inset-y-0 inset-e-0 inset-s-7 flex pt-2">
              {points.map((p, i) => (
                <div key={p.long} tabIndex={0} role="img" aria-label={`${p.long}: ${p.count}`} onPointerEnter={() => setHover(i)} onFocus={() => setHover(i)} onBlur={() => setHover(null)} className="relative flex flex-1 flex-col rounded focus-visible:outline-offset-0">
                  <div className="relative flex flex-1 items-end justify-center">
                    <div className={cn("w-[62%] max-w-6 rounded-t bg-brand transition-opacity", hover !== null && hover !== i && "opacity-40")} style={{ height: `${(p.count / top) * 100}%` }} />
                    {hover === i && (
                      <div className={cn("pointer-events-none absolute z-10 rounded-lg bg-navy px-2.5 py-1.5 text-xs whitespace-nowrap text-white shadow", i > 8 ? "inset-e-0" : i < 3 ? "inset-s-0" : "left-1/2 -translate-x-1/2")} style={{ bottom: `calc(${(p.count / top) * 100}% + 0.4rem)` }}>
                        <strong className="tabular-nums">{p.count}</strong> {p.long}
                      </div>
                    )}
                  </div>
                  <span className={cn("h-6 pt-1.5 text-center text-[0.6875rem] text-muted", i % 2 && "max-sm:invisible")}>{p.label}</span>
                </div>
              ))}
            </div>
          </div>
          <DataTable rows={points} first={t("month")} />
        </>
      )}
    </section>
  );
}

/** Statuses are stages in an order, so they keep that order and share one colour. */
export function StatusChart({ data }: { data: { status: string; label: string; count: number }[] }) {
  const { t } = useAdminI18n();
  const max = Math.max(...data.map((d) => d.count));
  const total = data.reduce((sum, d) => sum + d.count, 0);
  return (
    <section className="rounded-card border bg-surface p-5">
      <h2 className="font-semibold">{t("chartStatus")}</h2>
      {total === 0 ? <p className="grid h-48 place-items-center text-center text-sm text-muted">{t("noInquiriesYet")}</p> : (
        <table className="mt-4 w-full text-sm">
          <thead className="sr-only"><tr><th scope="col">{t("status")}</th><th scope="col">{t("count")}</th></tr></thead>
          <tbody>
            {data.map((d) => (
              <tr key={d.status} title={`${d.label}: ${d.count} (${Math.round((d.count / total) * 100)}%)`} className="group">
                <th scope="row" className="w-px py-2 pe-4 text-start font-normal whitespace-nowrap text-muted group-hover:text-ink">{d.label}</th>
                <td className="py-2"><span className="flex items-center gap-2.5"><span className="h-3.5 rounded-e bg-brand" style={{ width: `calc(${(d.count / max) * 100}% - ${(d.count / max) * 2.25}rem)` }} /><span className="font-medium tabular-nums">{d.count}</span></span></td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}

export function SiteStatus({ maintenance, availability }: { maintenance: boolean; availability: Availability }) {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  return (
    <section className="rounded-card border bg-surface p-5">
      <h2 className="font-semibold">{t("siteStatus")}</h2>
      <p className="mt-3 flex items-center gap-2 text-sm font-medium"><span aria-hidden className={cn("size-2.5 rounded-full", maintenance ? "bg-warning" : "bg-success")} />{t(maintenance ? "maintenance" : "online")}</p>
      <div className="mt-5 flex items-start justify-between gap-4">
        <div><Label htmlFor="maintenance">{t("maintenance")}</Label><p className="mt-1 text-sm text-muted">{t("maintenanceHint")}</p></div>
        <Switch id="maintenance" checked={maintenance} disabled={pending} onCheckedChange={(v) => void run(() => setSiteStatus({ maintenance_mode: v }), t("saved"))} />
      </div>
      <Label htmlFor="availability" className="mt-5 mb-2">{t("availability")}</Label>
      <Select id="availability" value={availability} disabled={pending} onChange={(e) => void run(() => setSiteStatus({ availability: e.target.value }), t("saved"))}>
        {availabilities.map((a) => <option key={a} value={a}>{t(a)}</option>)}
      </Select>
    </section>
  );
}
