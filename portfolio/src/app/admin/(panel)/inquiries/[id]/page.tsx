import { ArrowLeft, Mail } from "lucide-react";
import Link from "next/link";
import { notFound } from "next/navigation";
import { LocalTime } from "@/components/admin/bits";
import { InquiryControls, InquiryNotes, MarkRead } from "@/components/admin/inquiry-detail";
import { BrandIcon } from "@/components/shared/brand-icons";
import { Button } from "@/components/ui/button";
import { getDictionary } from "@/i18n";
import { getAdminI18n } from "@/i18n/admin-server";
import { localeNames } from "@/i18n/config";
import { requireAdmin } from "@/lib/auth/admin";
import { countryName } from "@/lib/countries";
import { rowOf } from "@/lib/store";
import { uuid } from "@/lib/validations/shared";
import type { InquiryDoc, NoteDoc } from "@/types/content";

export default async function InquiryPage({ params }: PageProps<"/admin/inquiries/[id]">) {
  const { db } = await requireAdmin();
  const [{ id }, { locale, t }] = await Promise.all([params, getAdminI18n()]);
  if (!uuid.safeParse(id).success) notFound();
  const ref = db.collection("inquiries").doc(id);
  const [inquiry, noteDocs] = await Promise.all([ref.get(), ref.collection("notes").orderBy("created_at", "desc").get()]);
  const i = rowOf<InquiryDoc>(inquiry);
  if (!i) notFound();
  const notes = noteDocs.docs.map((d) => rowOf<NoteDoc>(d)!);
  const c = getDictionary(locale).contact;
  const digits = i.phone.replace(/\D/g, "").replace(/^00/, "");
  const facts: [string, React.ReactNode][] = [
    [t("email"), <a key="e" href={`mailto:${i.email}`} className="break-all text-brand underline-offset-4 hover:underline"><bdi>{i.email}</bdi></a>],
    [t("phone"), i.phone && <a key="p" href={`tel:${i.phone.replace(/[^\d+]/g, "")}`} className="text-brand"><bdi dir="ltr">{i.phone}</bdi></a>],
    [t("company"), i.company && <bdi key="c">{i.company}</bdi>],
    [t("country"), countryName(i.country, locale)],
    [t("projectType"), (c.types as Record<string, string>)[i.project_type] ?? i.project_type],
    [t("budget"), (c.budgets as Record<string, string>)[i.budget] ?? i.budget],
    [t("language"), localeNames[i.locale]],
    [t("received"), <LocalTime key="t" value={i.created_at} withTime />],
  ];
  return (
    <>
      {!i.is_read && <MarkRead id={i.id} />}
      <Link href="/admin/inquiries" className="mb-3 inline-flex min-h-10 items-center gap-2 text-sm font-medium text-muted hover:text-ink"><ArrowLeft className="size-4 rtl:rotate-180" />{t("inquiries")}</Link>
      <h1 className="mb-5 text-2xl font-semibold"><bdi>{i.name}</bdi></h1>
      <div className="grid items-start gap-5 lg:grid-cols-[1fr_21rem]">
        <div className="space-y-5">
          <section className="rounded-card border bg-surface p-5 sm:p-6">
            <h2 className="font-semibold">{t("message")}</h2>
            <p dir="auto" lang={i.locale} className="mt-3 leading-relaxed break-words whitespace-pre-wrap">{i.message}</p>
            <div className="mt-6 flex flex-wrap gap-2">
              <Button asChild><a href={`mailto:${i.email}`}><Mail />{t("reply")}</a></Button>
              {digits.length >= 8 && <Button asChild variant="outline"><a href={`https://wa.me/${digits}`} target="_blank" rel="noopener noreferrer"><BrandIcon name="whatsapp" className="size-4" />{t("whatsapp")}</a></Button>}
            </div>
          </section>
          <InquiryNotes inquiryId={i.id} notes={notes} />
        </div>
        <div className="space-y-5 max-lg:row-start-1">
          <InquiryControls id={i.id} status={i.status} />
          <dl className="divide-y rounded-card border bg-surface px-5 py-1 text-sm">
            {facts.filter(([, v]) => v).map(([label, value]) => <div key={label} className="flex justify-between gap-5 py-3"><dt className="text-muted">{label}</dt><dd className="text-end font-medium">{value}</dd></div>)}
          </dl>
        </div>
      </div>
    </>
  );
}
