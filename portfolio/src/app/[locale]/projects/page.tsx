import type { Metadata } from "next";
import Link from "next/link";
import { cardLabels } from "@/components/public/project-card";
import { ProjectExplorer } from "@/components/public/project-explorer";
import { PageHeader } from "@/components/public/sections";
import { buttonVariants } from "@/components/ui/button";
import { getProjects } from "@/lib/content";
import { resolveLocale } from "@/lib/locale";
import { pageMetadata } from "@/lib/seo";
import { cn } from "@/lib/utils";

// Reads the filters from the address, so it renders per request. The project list itself stays cached.
export const revalidate = 0;

export async function generateMetadata({ params }: PageProps<"/[locale]/projects">): Promise<Metadata> {
  const { locale, t } = await resolveLocale(params);
  return pageMetadata({ locale, path: "/projects", title: t.projects.title, description: t.projects.text });
}

export default async function ProjectsPage({ params, searchParams }: PageProps<"/[locale]/projects">) {
  const { locale, t } = await resolveLocale(params);
  const [projects, query] = await Promise.all([getProjects(locale), searchParams]);
  const one = (key: string) => (typeof query[key] === "string" ? query[key].slice(0, 100) : "");

  return (
    <>
      <PageHeader title={t.projects.title} text={t.projects.text} />
      <div className="shell pb-[clamp(4rem,8vw,7rem)]">
        {projects.length === 0 ? (
          <div className="rounded-card border border-dashed px-6 py-20 text-center">
            <h2 className="type-heading">{t.projects.emptyTitle}</h2>
            <p className="mx-auto mt-3 max-w-md leading-relaxed text-muted">{t.projects.emptyText}</p>
            <Link href={`/${locale}/contact`} className={cn(buttonVariants(), "mt-7")}>{t.cta.discuss}</Link>
          </div>
        ) : (
          <ProjectExplorer
            projects={projects}
            locale={locale}
            initial={{ q: one("q"), category: one("category"), tech: one("tech"), featured: one("featured") === "1" }}
            labels={{
              ...cardLabels(t),
              search: t.projects.search, category: t.projects.category, technology: t.projects.technology,
              allCategories: t.projects.allCategories, allTechnologies: t.projects.allTechnologies,
              featuredOnly: t.projects.featuredOnly, clear: t.projects.clear, noMatch: t.projects.noMatch,
              counts: Array.from({ length: projects.length + 1 }, (_, n) => (n === 0 ? "" : t.projects.count(n))),
            }}
          />
        )}
      </div>
    </>
  );
}
