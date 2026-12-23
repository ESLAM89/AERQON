import type { Metadata } from "next";
import Image from "next/image";
import Link from "next/link";
import { AvailabilityStatus } from "@/components/public/availability";
import { HeroFlow } from "@/components/public/hero-flow";
import { cardLabels, ProjectCard } from "@/components/public/project-card";
import { ContactCta, groupSkills, SkillMark } from "@/components/public/sections";
import { Icon } from "@/components/shared/icon";
import { Prose } from "@/components/shared/rich-content";
import { buttonVariants } from "@/components/ui/button";
import { getProjects, getServices, getSettings, getSkills, getSocialLinks, getTestimonials } from "@/lib/content";
import { resolveLocale } from "@/lib/locale";
import { jsonLd, pageMetadata, personSchema } from "@/lib/seo";
import { cn } from "@/lib/utils";

export async function generateMetadata({ params }: PageProps<"/[locale]">): Promise<Metadata> {
  return pageMetadata({ locale: (await resolveLocale(params)).locale });
}

export default async function HomePage({ params }: PageProps<"/[locale]">) {
  const { locale, t } = await resolveLocale(params);
  const [settings, projects, services, skills, testimonials, social] = await Promise.all([
    getSettings(), getProjects(locale), getServices(locale), getSkills(locale), getTestimonials(locale), getSocialLinks(),
  ]);
  const text = settings.text[locale];
  const featured = projects.filter((p) => p.featured).slice(0, 5);
  const quotes = testimonials.slice(0, 4);
  const person = await personSchema(locale, social.map((s) => s.url));

  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={jsonLd(person)} />

      <section className="overflow-hidden bg-navy text-white [&_:focus-visible]:outline-sky">
        <div className="shell grid gap-14 pt-12 pb-16 sm:pt-16 lg:grid-cols-[1.12fr_1fr] lg:items-center lg:gap-16 lg:pt-20 lg:pb-24">
          <div>
            <p className="text-lg font-bold tracking-tight">{text.site_name}</p>
            <p className="mt-0.5 text-white/75">{text.professional_title}</p>
            <h1 className="type-hero mt-8">{text.hero_headline}</h1>
            <p className="type-lead mt-6 max-w-xl text-white/80">{text.hero_description}</p>
            <div className="mt-9 flex flex-col gap-3 sm:flex-row">
              <Link href={`/${locale}/projects`} className={buttonVariants({ size: "lg" })}>{t.cta.explore}</Link>
              <Link href={`/${locale}/contact`} className={buttonVariants({ variant: "outline-light", size: "lg" })}>{t.cta.discuss}</Link>
            </div>
            <AvailabilityStatus value={settings.availability} note={text.availability_note} t={t} className="mt-8 text-white/90" />
          </div>
          <HeroFlow t={t.hero} portrait={settings.profileImage?.url ?? null} initials="EH" rtl={locale === "ar"} />
        </div>
      </section>

      {text.home_intro && (
        <section className="shell section grid gap-8 lg:grid-cols-[1fr_1.25fr] lg:gap-16">
          <h2 className="type-title text-navy">{t.home.intro}</h2>
          <div>
            <Prose text={text.home_intro} />
            {text.highlights.length > 0 && (
              <ul className="mt-8 divide-y border-y">
                {text.highlights.map((h) => <li key={h} className="py-3.5 font-medium">{h}</li>)}
              </ul>
            )}
            <Link href={`/${locale}/about`} className={cn(buttonVariants({ variant: "outline" }), "mt-8")}>{t.cta.more}</Link>
          </div>
        </section>
      )}

      {featured.length > 0 && (
        <section className="shell pb-[clamp(4rem,8vw,7rem)]">
          <div className="flex flex-wrap items-end justify-between gap-6">
            <div>
              <h2 className="type-title text-navy">{t.home.featured}</h2>
              <p className="type-lead mt-2 text-muted">{t.home.featuredText}</p>
            </div>
            <Link href={`/${locale}/projects`} className={buttonVariants({ variant: "outline" })}>{t.cta.allProjects}</Link>
          </div>
          <ul className="mt-10 grid gap-6 sm:grid-cols-2">
            {featured.map((p, i) => (
              <li key={p.id} className={cn((i === 0 || (featured.length % 2 === 0 && i === featured.length - 1)) && "sm:col-span-2")}>
                <ProjectCard project={p} locale={locale} labels={cardLabels(t)} heading="h3" wide={i === 0 || (featured.length % 2 === 0 && i === featured.length - 1)} />
              </li>
            ))}
          </ul>
        </section>
      )}

      {services.length > 0 && (
        <section className="border-y bg-surface">
          <div className="shell section">
            <div className="flex flex-wrap items-end justify-between gap-6">
              <h2 className="type-title max-w-2xl text-navy">{t.home.services}</h2>
              <Link href={`/${locale}/services`} className={buttonVariants({ variant: "outline" })}>{t.cta.allServices}</Link>
            </div>
            <ul className="mt-8 grid gap-x-16 md:grid-cols-2">
              {services.map((s) => (
                <li key={s.id} className="border-b md:[&:nth-last-child(-n+2)]:border-b-0 last:border-b-0">
                  <Link href={`/${locale}/services#${s.slug}`} className="group flex items-start gap-5 rounded-control py-6">
                    <Icon name={s.icon} className="mt-1 size-6 shrink-0 text-brand" />
                    <span>
                      <span className="type-heading block transition-colors group-hover:text-brand">{s.title}</span>
                      <span className="mt-1.5 block leading-relaxed text-muted">{s.description}</span>
                    </span>
                  </Link>
                </li>
              ))}
            </ul>
          </div>
        </section>
      )}

      {skills.length > 0 && (
        <section className="shell section">
          <h2 className="type-title text-navy">{t.home.stack}</h2>
          <dl className="mt-8 divide-y border-t">
            {groupSkills(skills).map(({ category, items }) => (
              <div key={category} className="grid gap-3 py-5 md:grid-cols-[15rem_1fr] md:gap-10">
                <dt className="text-muted">{t.skills.categories[category]}</dt>
                <dd className="flex flex-wrap gap-x-7 gap-y-3">
                  {items.map((s) => <span key={s.id} className="inline-flex items-center gap-2.5 font-medium"><SkillMark skill={s} />{s.name}</span>)}
                </dd>
              </div>
            ))}
          </dl>
        </section>
      )}

      {quotes.length > 0 && (
        <section className="border-t bg-surface">
          <div className="shell section">
            <h2 className="type-title text-navy">{t.home.testimonials}</h2>
            <ul className={cn("mt-10 grid gap-x-16 gap-y-12", quotes.length > 1 && "md:grid-cols-2")}>
              {quotes.map((q) => (
                <li key={q.id}>
                  <figure className="flex h-full flex-col gap-6 border-s-2 border-sky ps-6">
                    <blockquote className="type-lead whitespace-pre-line">{q.content}</blockquote>
                    <figcaption className="mt-auto flex items-center gap-3">
                      {q.image && <Image src={q.image.url} alt="" width={48} height={48} className="size-12 rounded-full object-cover" />}
                      <span>
                        <span className="block font-semibold">{q.name}</span>
                        <span className="block text-sm text-muted">{[q.position, q.company].filter(Boolean).join(locale === "ar" ? "، " : ", ")}</span>
                      </span>
                    </figcaption>
                  </figure>
                </li>
              ))}
            </ul>
          </div>
        </section>
      )}

      <div className="pt-[clamp(3rem,6vw,5rem)]">
        <ContactCta locale={locale} t={t} whatsapp={settings.whatsapp} title={t.home.contactTitle} text={t.home.contactText} />
      </div>
    </>
  );
}
