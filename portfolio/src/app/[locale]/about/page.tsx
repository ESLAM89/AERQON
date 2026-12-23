import { Download } from "lucide-react";
import type { Metadata } from "next";
import Image from "next/image";
import { AvailabilityStatus } from "@/components/public/availability";
import { ContactCta, ProcessLine } from "@/components/public/sections";
import { Prose } from "@/components/shared/rich-content";
import { buttonVariants } from "@/components/ui/button";
import { getSettings, getSocialLinks } from "@/lib/content";
import { resolveLocale } from "@/lib/locale";
import { jsonLd, pageMetadata, personSchema } from "@/lib/seo";
import { cn } from "@/lib/utils";

export async function generateMetadata({ params }: PageProps<"/[locale]/about">): Promise<Metadata> {
  const { locale, t } = await resolveLocale(params);
  const text = (await getSettings()).text[locale];
  return pageMetadata({ locale, path: "/about", title: t.about.title, description: text.about_introduction });
}

export default async function AboutPage({ params }: PageProps<"/[locale]/about">) {
  const { locale, t } = await resolveLocale(params);
  const [settings, social] = await Promise.all([getSettings(), getSocialLinks()]);
  const text = settings.text[locale];
  // Falls back to the other language's file: a CV in either language beats none.
  const cv = settings.cv[locale] ?? settings.cv[locale === "ar" ? "en" : "ar"];
  const sections = [
    [t.about.background, text.about_background],
    [t.about.philosophy, text.about_philosophy],
    [t.about.expertise, text.about_expertise],
    [t.about.business, text.about_business],
  ].filter(([, body]) => body);

  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={jsonLd({ "@type": "ProfilePage", mainEntity: await personSchema(locale, social.map((s) => s.url)) })} />
      <div className={cn("shell grid gap-10 pt-14 pb-12 sm:pt-20 lg:pb-20", settings.profileImage && "lg:grid-cols-[1fr_22rem] lg:items-center lg:gap-16")}>
        <div>
          <h1 className="type-hero text-navy">{t.about.title} <span className="sr-only">{text.site_name}</span></h1>
          {text.about_introduction && <Prose text={text.about_introduction} className="mt-6 max-w-2xl [&_p]:text-[1.25rem] [&_p]:text-ink" />}
          <AvailabilityStatus value={settings.availability} note={text.availability_note} t={t} className="mt-7" />
          {cv && (
            <a href={`${cv}?download=`} className={cn(buttonVariants({ size: "lg" }), "mt-8")}><Download />{t.cta.cv}</a>
          )}
        </div>
        {settings.profileImage && (
          <div className="relative aspect-[4/5] w-full max-w-sm overflow-hidden rounded-[1.75rem] bg-navy">
            <Image src={settings.profileImage.url} alt={t.hero.portrait} fill priority sizes="(min-width: 1024px) 352px, 90vw" className="object-cover" />
          </div>
        )}
      </div>

      {sections.length > 0 && (
        <div className="shell pb-[clamp(3rem,6vw,5rem)]">
          {sections.map(([title, body]) => (
            <section key={title} className="grid gap-4 border-t py-9 lg:grid-cols-[20rem_1fr] lg:gap-10 lg:py-12">
              <h2 className="type-heading text-navy">{title}</h2>
              <Prose text={body} className="max-w-prose" />
            </section>
          ))}
        </div>
      )}

      {text.process.length > 0 && (
        <section className="border-y bg-surface">
          <div className="shell section grid gap-10 lg:grid-cols-[20rem_1fr]">
            <h2 className="type-title text-navy">{t.about.process}</h2>
            <ProcessLine steps={text.process} />
          </div>
        </section>
      )}

      {text.highlights.length > 0 && (
        <section className="shell section">
          <h2 className="type-title text-navy">{t.about.highlights}</h2>
          <ul className="mt-8 grid gap-x-12 sm:grid-cols-2 lg:grid-cols-3">
            {text.highlights.map((h) => <li key={h} className="border-t-2 border-sky py-5 text-lg font-semibold">{h}</li>)}
          </ul>
        </section>
      )}
      <ContactCta locale={locale} t={t} whatsapp={settings.whatsapp} title={t.home.contactTitle} text={t.home.contactText} />
    </>
  );
}
