import Link from "next/link";
import { PageTitle } from "@/components/admin/bits";
import { MediaGrid, MediaUploader } from "@/components/admin/media-library";
import { Button } from "@/components/ui/button";
import { Input, Select } from "@/components/ui/input";
import { getAdminI18n } from "@/i18n/admin-server";
import { requireAdmin } from "@/lib/auth/admin";
import { folders } from "@/lib/media";
import { MEDIA_PAGE, queryMedia } from "@/lib/media-store";

export default async function MediaPage({ searchParams }: PageProps<"/admin/media">) {
  const { db } = await requireAdmin();
  const [{ t }, query] = await Promise.all([getAdminI18n(), searchParams]);
  const one = (key: string) => (typeof query[key] === "string" ? query[key].slice(0, 100) : "");
  const filters = { q: one("q"), kind: one("kind"), folder: one("folder") };
  const page = Math.max(1, Number.parseInt(one("page"), 10) || 1);
  const { items, total } = await queryMedia(db, { ...filters, page });
  const pages = Math.max(1, Math.ceil(total / MEDIA_PAGE));
  const filtered = Object.values(filters).some(Boolean);
  const link = (n: number) => `?${new URLSearchParams({ ...Object.fromEntries(Object.entries(filters).filter(([, v]) => v)), page: String(n) })}`;
  return (
    <>
      <PageTitle title={t("media")} />
      <MediaUploader />
      <form role="search" className="mb-4 grid grid-cols-2 gap-3 md:grid-cols-[1fr_10rem_10rem_auto]">
        <div className="col-span-2 md:col-span-1"><Input type="search" name="q" defaultValue={filters.q} placeholder={t("search")} aria-label={t("search")} /></div>
        <Select name="kind" defaultValue={filters.kind} aria-label={t("type")}><option value="">{t("type")}: {t("all")}</option><option value="image">{t("imagesOnly")}</option><option value="document">{t("documentsOnly")}</option></Select>
        <Select name="folder" defaultValue={filters.folder} aria-label={t("folder")}><option value="">{t("folder")}: {t("all")}</option>{folders.map((f) => <option key={f} value={f}>{t(f)}</option>)}</Select>
        <div className="col-span-2 flex gap-2 md:col-span-1"><Button type="submit" variant="outline" className="max-md:flex-1">{t("apply")}</Button>{filtered && <Button asChild variant="ghost"><Link href="/admin/media">{t("clear")}</Link></Button>}</div>
      </form>
      <MediaGrid items={items} filtered={filtered} />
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
