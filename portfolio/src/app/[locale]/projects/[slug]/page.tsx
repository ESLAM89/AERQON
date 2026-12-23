import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { ProjectDetail } from "@/components/public/project-detail";
import { ContactCta } from "@/components/public/sections";
import { getProject, getProjects, getSettings } from "@/lib/content";
import { resolveLocale } from "@/lib/locale";
import { absolute, jsonLd, pageMetadata } from "@/lib/seo";

type Props = PageProps<"/[locale]/projects/[slug]">;
export const generateStaticParams = () => [];

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const { locale } = await resolveLocale(params);
  const { slug } = await params;
  const project = await getProject(slug, locale);
  if (!project) return {};
  return pageMetadata({
    locale,
    path: `/projects/${slug}`,
    title: project.seoTitle || project.title,
    description: project.seoDescription || project.summary,
    image: project.cover,
    article: true,
  });
}

export default async function ProjectPage({ params }: Props) {
  const { locale, t } = await resolveLocale(params);
  const { slug } = await params;
  const project = await getProject(slug, locale);
  if (!project) notFound();
  const [all, settings] = await Promise.all([getProjects(locale), getSettings()]);

  // Same category counts most, then each shared technology.
  const score = (p: (typeof all)[number]) =>
    (p.category && p.category.slug === project.categorySlug ? 3 : 0) + p.technologies.filter((x) => project.technologies.includes(x)).length;
  const related = all
    .filter((p) => p.id !== project.id && score(p) > 0)
    .sort((a, b) => score(b) - score(a))
    .slice(0, 3);

  const platforms = [project.links.googlePlay && "Android", project.links.appStore && "iOS", project.links.live && "Web"].filter(Boolean);
  const elsewhere = [project.links.live, project.links.googlePlay, project.links.appStore].filter(Boolean);
  const schema = {
    "@type": "SoftwareApplication",
    name: project.title,
    description: project.summary,
    url: absolute(`/${locale}/projects/${slug}`),
    image: project.cover?.url,
    applicationCategory: "BusinessApplication",
    operatingSystem: platforms.length ? platforms.join(", ") : undefined,
    inLanguage: locale,
    author: { "@type": "Person", "@id": absolute("/#person"), name: settings.text[locale].site_name },
    sameAs: elsewhere.length ? elsewhere : undefined,
  };

  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={jsonLd(schema)} />
      <ProjectDetail project={project} related={related} locale={locale} t={t} />
      <ContactCta locale={locale} t={t} whatsapp={settings.whatsapp} title={t.project.contactTitle} text={t.project.contactText} />
    </>
  );
}
