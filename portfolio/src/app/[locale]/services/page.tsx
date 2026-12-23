import type { Metadata } from "next";
import Link from "next/link";
import { ContactCta, PageHeader } from "@/components/public/sections";
import { Icon } from "@/components/shared/icon";
import { buttonVariants } from "@/components/ui/button";
import { getServices, getSettings } from "@/lib/content";
import { resolveLocale } from "@/lib/locale";
import { pageMetadata } from "@/lib/seo";
import { cn } from "@/lib/utils";

export async function generateMetadata({ params }: PageProps<"/[locale]/services">): Promise<Metadata> {
  const { locale, t } = await resolveLocale(params);
  return pageMetadata({ locale, path: "/services", title: t.services.title, description: t.services.text });
}

export default async function ServicesPage({ params }: PageProps<"/[locale]/services">) {
  const { locale, t } = await resolveLocale(params);
  const [services, settings] = await Promise.all([getServices(locale), getSettings()]);
  return (
    <>
      <PageHeader title={t.services.title} text={t.services.text} />
      <div className="shell pb-[clamp(4rem,8vw,7rem)]">
        {services.length === 0 && <p className="rounded-card border border-dashed px-6 py-16 text-center text-muted">{t.services.empty}</p>}
        {services.map((s) => (
          <section key={s.id} id={s.slug} className="grid scroll-mt-20 gap-x-12 gap-y-6 border-t py-10 lg:grid-cols-[1.25fr_1fr] lg:py-14">
            <div className="flex gap-5">
              <span className="grid size-12 shrink-0 place-items-center rounded-xl bg-tint text-brand"><Icon name={s.icon} className="size-6" /></span>
              <div>
                <h2 className="type-title text-[1.625rem]">{s.title}</h2>
                <p className="type-lead mt-3 max-w-prose text-muted">{s.description}</p>
              </div>
            </div>
            <div className="ps-17 lg:ps-0">
              {s.features.length > 0 && (
                <ul className="space-y-2.5">
                  {s.features.map((f) => (
                    <li key={f} className="flex gap-3"><span aria-hidden className="mt-[0.55em] size-2 shrink-0 rounded-full border-2 border-brand" />{f}</li>
                  ))}
                </ul>
              )}
              {s.clients && <p className="mt-5 text-sm leading-relaxed text-muted"><strong className="font-semibold text-ink">{t.services.clients}{locale === "ar" ? "" : ":"}</strong> {s.clients}</p>}
              <Link href={`/${locale}/contact?service=${encodeURIComponent(s.title)}`} className={cn(buttonVariants({ variant: "outline" }), "mt-6")}>
                {s.cta || t.services.cta}<span className="sr-only">: {s.title}</span>
              </Link>
            </div>
          </section>
        ))}
      </div>
      <ContactCta locale={locale} t={t} whatsapp={settings.whatsapp} title={t.home.contactTitle} text={t.home.contactText} />
    </>
  );
}
