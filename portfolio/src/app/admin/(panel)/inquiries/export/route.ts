import { getDictionary } from "@/i18n";
import { getAdminI18n } from "@/i18n/admin-server";
import { getAdmin } from "@/lib/auth/admin";
import { countryName } from "@/lib/countries";
import { inquiryQuery, readInquiryFilters } from "@/lib/inquiry-query";
import { toCsv } from "@/lib/text";

const CHUNK = 500;

/** The inquiries behind the current filters as a CSV file, all pages included. */
export async function GET(request: Request) {
  const admin = await getAdmin();
  if (!admin) return new Response("Unauthorized", { status: 401 });
  const { locale, t } = await getAdminI18n();
  const params = new URL(request.url).searchParams;
  const filters = readInquiryFilters((key) => params.get(key));
  const { types, budgets } = getDictionary(locale).contact as { types: Record<string, string>; budgets: Record<string, string> };

  const rows: unknown[][] = [[t("received"), t("name"), t("company"), t("email"), t("phone"), t("country"), t("projectType"), t("budget"), t("status"), t("language"), t("message")]];
  for (let from = 0; ; from += CHUNK) {
    const { data, error } = await inquiryQuery(admin.db, filters).range(from, from + CHUNK - 1);
    if (error && error.code !== "PGRST103") {
      console.error("CSV export failed", error);
      return new Response("Export failed", { status: 500 });
    }
    for (const i of data ?? [])
      rows.push([i.created_at, i.name, i.company, i.email, i.phone, countryName(i.country, locale), types[i.project_type] ?? i.project_type, budgets[i.budget] ?? i.budget, t(i.status), i.locale, i.message]);
    if ((data?.length ?? 0) < CHUNK) break;
  }
  return new Response(toCsv(rows), {
    headers: {
      "Content-Type": "text/csv; charset=utf-8",
      "Content-Disposition": `attachment; filename="inquiries-${new Date().toISOString().slice(0, 10)}.csv"`,
      "Cache-Control": "no-store",
    },
  });
}
