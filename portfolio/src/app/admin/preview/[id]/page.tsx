import { ArrowLeft } from "lucide-react";
import Link from "next/link";
import { notFound } from "next/navigation";
import { ProjectDetail } from "@/components/public/project-detail";
import { getDictionary } from "@/i18n";
import { getAdminI18n } from "@/i18n/admin-server";
import { dir, isLocale, localeNames, locales } from "@/i18n/config";
import { requireAdmin } from "@/lib/auth/admin";
import { toProjectDetail } from "@/lib/content";
import { rowOf } from "@/lib/store";
import { uuid } from "@/lib/validations/shared";
import type { ProjectDoc } from "@/types/content";

/** The real project page, fed with whatever is saved, for the owner only. */
export default async function PreviewPage({ params, searchParams }: PageProps<"/admin/preview/[id]">) {
  const { db } = await requireAdmin();
  const [{ id }, { lang }, admin] = await Promise.all([params, searchParams, getAdminI18n()]);
  if (!uuid.safeParse(id).success) notFound();
  const locale = isLocale(lang) ? lang : admin.locale;
  const data = rowOf<ProjectDoc>(await db.collection("projects").doc(id).get());
  if (!data) notFound();
  const project = await toProjectDetail(data, locale);
  const { t } = admin;
  return (
    <>
      <div className="sticky top-0 z-40 flex flex-wrap items-center gap-x-5 gap-y-1 bg-navy px-4 py-2 text-sm text-white">
        <Link href={`/admin/projects/${id}`} className="inline-flex min-h-10 items-center gap-2 font-medium"><ArrowLeft className="size-4 rtl:rotate-180" />{t("backToEdit")}</Link>
        <span className="text-white/75">{t(data.publication === "published" ? "previewLive" : "previewBanner")}</span>
        <span className="ms-auto flex gap-1">
          {locales.map((l) => (
            <Link key={l} href={`?lang=${l}`} lang={l} aria-current={l === locale ? "true" : undefined} className="inline-flex min-h-10 items-center rounded-lg px-3 aria-[current=true]:bg-white/15">{localeNames[l]}</Link>
          ))}
        </span>
      </div>
      <div lang={locale} dir={dir(locale)}>
        {project ? <ProjectDetail project={project} related={[]} locale={locale} t={getDictionary(locale)} /> : <p className="py-32 text-center text-muted">{t("previewMissing")}</p>}
      </div>
    </>
  );
}
