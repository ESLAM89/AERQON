import { Mail } from "lucide-react";
import type { Metadata } from "next";
import { AvailabilityStatus } from "@/components/public/availability";
import { ContactForm } from "@/components/public/contact-form";
import { PageHeader } from "@/components/public/sections";
import { BrandIcon } from "@/components/shared/brand-icons";
import { buttonVariants } from "@/components/ui/button";
import { getSettings, getSocialLinks } from "@/lib/content";
import { countryOptions } from "@/lib/countries";
import { resolveLocale } from "@/lib/locale";
import { pageMetadata } from "@/lib/seo";
import { cn } from "@/lib/utils";

export async function generateMetadata({ params }: PageProps<"/[locale]/contact">): Promise<Metadata> {
  const { locale, t } = await resolveLocale(params);
  return pageMetadata({ locale, path: "/contact", title: t.nav.contact, description: t.home.contactText });
}

export default async function ContactPage({ params }: PageProps<"/[locale]/contact">) {
  const { locale, t } = await resolveLocale(params);
  const [settings, social] = await Promise.all([getSettings(), getSocialLinks()]);
  const direct = settings.whatsapp || settings.email || social.length > 0;
  const form = settings.formEnabled;
  return (
    <>
      <PageHeader title={t.contact.title} text={form || !direct ? t.contact.text : t.contact.directText}>
        <AvailabilityStatus value={settings.availability} note={settings.text[locale].availability_note} t={t} className="mt-6" />
      </PageHeader>
      <div className={cn("shell grid gap-12 pb-[clamp(4rem,8vw,7rem)]", direct && form && "lg:grid-cols-[1fr_20rem] lg:gap-16")}>
        {form ? (
          <ContactForm locale={locale} t={{ ...t.contact, errors: t.errors }} countries={countryOptions(locale)} />
        ) : !direct && (
          <p className="rounded-card border border-dashed px-6 py-16 text-center text-muted">{t.contact.closed}</p>
        )}
        {direct && (
          <aside className={cn(form && "lg:border-s lg:ps-10")}>
            {form && <h2 className="type-heading text-navy">{t.contact.direct}</h2>}
            <div className={cn("flex flex-col gap-3", form ? "mt-5" : "sm:flex-row sm:flex-wrap")}>
              {settings.whatsapp && (
                <a href={`https://wa.me/${settings.whatsapp}`} target="_blank" rel="noopener noreferrer" className={buttonVariants({ variant: "navy", size: "lg" })}>
                  <BrandIcon name="whatsapp" className="size-5" />{t.cta.whatsapp}
                </a>
              )}
              {settings.email && (
                <a href={`mailto:${settings.email}`} className={buttonVariants({ variant: "outline", size: "lg" })}><Mail />{t.cta.email}</a>
              )}
            </div>
            {!form && social.length > 0 && (
              <ul className="mt-3 flex flex-col gap-3 sm:flex-row sm:flex-wrap">
                {social.map((s) => (
                  <li key={s.platform}>
                    <a href={s.url} target="_blank" rel="noopener noreferrer me" className={cn(buttonVariants({ variant: "navy", size: "lg" }), "w-full")}>
                      <BrandIcon name={s.platform} className="size-5" />{t.platforms[s.platform]}
                    </a>
                  </li>
                ))}
              </ul>
            )}
            {form && social.length > 0 && (
              <ul className="mt-6 flex flex-wrap gap-2">
                {social.map((s) => (
                  <li key={s.platform}>
                    <a href={s.url} target="_blank" rel="noopener noreferrer me" aria-label={t.platforms[s.platform]} className={buttonVariants({ variant: "outline", size: "icon" })}>
                      <BrandIcon name={s.platform} className="size-5" />
                    </a>
                  </li>
                ))}
              </ul>
            )}
          </aside>
        )}
      </div>
    </>
  );
}
