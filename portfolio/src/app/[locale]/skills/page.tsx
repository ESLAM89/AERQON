import type { Metadata } from "next";
import { ContactCta, groupSkills, PageHeader, SkillMark } from "@/components/public/sections";
import { getSettings, getSkills } from "@/lib/content";
import { resolveLocale } from "@/lib/locale";
import { pageMetadata } from "@/lib/seo";

export async function generateMetadata({ params }: PageProps<"/[locale]/skills">): Promise<Metadata> {
  const { locale, t } = await resolveLocale(params);
  return pageMetadata({ locale, path: "/skills", title: t.skills.title, description: t.skills.text });
}

export default async function SkillsPage({ params }: PageProps<"/[locale]/skills">) {
  const { locale, t } = await resolveLocale(params);
  const [skills, settings] = await Promise.all([getSkills(locale), getSettings()]);
  return (
    <>
      <PageHeader title={t.skills.title} text={t.skills.text} />
      <div className="shell pb-[clamp(4rem,8vw,7rem)]">
        {skills.length === 0 && <p className="rounded-card border border-dashed px-6 py-16 text-center text-muted">{t.skills.empty}</p>}
        <div className="columns-1 gap-6 md:columns-2 lg:columns-3">
          {groupSkills(skills).map(({ category, items }) => (
            <section key={category} className="mb-6 break-inside-avoid rounded-card border bg-surface p-6">
              <h2 className="type-heading text-navy">{t.skills.categories[category]}</h2>
              <ul className="mt-4 divide-y">
                {items.map((s) => <li key={s.id} className="flex items-center gap-3.5 py-3 font-medium last:pb-0"><SkillMark skill={s} />{s.name}</li>)}
              </ul>
            </section>
          ))}
        </div>
      </div>
      <ContactCta locale={locale} t={t} whatsapp={settings.whatsapp} title={t.home.contactTitle} text={t.home.contactText} />
    </>
  );
}
