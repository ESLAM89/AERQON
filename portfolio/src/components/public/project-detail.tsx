import { ArrowLeft, ExternalLink } from "lucide-react";
import Link from "next/link";
import { BrandIcon } from "@/components/shared/brand-icons";
import { Prose, RichContent } from "@/components/shared/rich-content";
import { Badge } from "@/components/ui/badge";
import { buttonVariants } from "@/components/ui/button";
import type { Dictionary } from "@/i18n";
import type { Locale } from "@/i18n/config";
import type { ProjectCard as Card, ProjectDetail as Project } from "@/lib/content";
import { cn } from "@/lib/utils";
import { Gallery } from "./gallery";
import { cardLabels, ProjectCard } from "./project-card";
import { ProjectCover } from "./project-cover";
import { ProcessLine } from "./sections";

function Section({ title, children, wide }: { title: string; children: React.ReactNode; wide?: boolean }) {
  return (
    <section className="grid gap-x-10 gap-y-5 border-t py-10 lg:grid-cols-[15rem_1fr] lg:py-14">
      <h2 className="type-heading text-navy lg:sticky lg:top-24 lg:self-start">{title}</h2>
      <div className={cn(!wide && "max-w-prose")}>{children}</div>
    </section>
  );
}

const List = ({ items }: { items: string[] }) => (
  <ul className="grid gap-x-8 gap-y-3 sm:grid-cols-2">
    {items.map((item, i) => (
      <li key={i} className="flex gap-3 leading-relaxed text-ink/85">
        <span aria-hidden className="mt-[0.6em] size-2 shrink-0 rounded-full border-2 border-brand" />
        {item}
      </li>
    ))}
  </ul>
);

/** Renders only the sections that have content. Shared by the public page and the admin preview. */
export function ProjectDetail({ project: p, related, locale, t }: {
  project: Project; related: Card[]; locale: Locale; t: Dictionary;
}) {
  const l = t.project;
  const challenges = p.challenges.filter((c) => c.challenge || c.solution);
  const facts: [string, React.ReactNode][] = [
    [l.status, t.projects.status[p.status]],
    [l.category, p.category],
    [l.client, p.clientName],
    [l.duration, p.duration],
  ];
  const links = [
    { href: p.links.live, label: l.live, icon: <ExternalLink /> },
    { href: p.links.googlePlay, label: l.googlePlay, icon: <ExternalLink /> },
    { href: p.links.appStore, label: l.appStore, icon: <ExternalLink /> },
    { href: p.links.github, label: l.github, icon: <BrandIcon name="github" className="size-4" /> },
  ].filter((x): x is typeof x & { href: string } => Boolean(x.href));
  const hasOverview = p.content.some((b) => b.text.trim());

  return (
    <article className="shell pt-8 pb-16 sm:pt-12">
      <Link href={`/${locale}/projects`} className="inline-flex min-h-11 items-center gap-2 rounded-control text-sm font-medium text-muted hover:text-ink">
        <ArrowLeft aria-hidden className="size-4 rtl:rotate-180" />{l.back}
      </Link>
      <header className="mt-4 grid gap-8 lg:grid-cols-[1fr_19rem] lg:items-end">
        <div>
          <h1 className="type-hero text-navy">{p.title}</h1>
          <p className="type-lead mt-5 max-w-2xl text-muted">{p.summary}</p>
          {links.length > 0 && (
            <div className="mt-7 flex flex-wrap gap-3">
              {links.map((x, i) => (
                <a key={x.label} href={x.href} target="_blank" rel="noopener noreferrer" className={buttonVariants({ variant: i ? "outline" : "primary" })}>
                  {x.icon}{x.label}
                </a>
              ))}
            </div>
          )}
        </div>
        <dl aria-label={l.facts} className="grid grid-cols-2 gap-x-6 gap-y-4 lg:grid-cols-1 lg:gap-y-0 lg:divide-y">
          {facts.filter(([, value]) => value).map(([label, value]) => (
            <div key={label} className="lg:flex lg:justify-between lg:gap-6 lg:py-2.5">
              <dt className="text-sm text-muted">{label}</dt>
              <dd className="text-sm font-medium lg:text-end">{value}</dd>
            </div>
          ))}
        </dl>
      </header>

      {p.cover ? <ProjectCover cover={p.cover} title={p.title} slug={p.slug} priority sizes="(min-width: 1216px) 1136px, 100vw" className="mt-10 mb-12 aspect-[16/10] w-full rounded-[1.75rem] sm:aspect-[2/1] lg:mb-16" /> : <div className="mt-12" />}

      {hasOverview && <Section title={l.overview}><RichContent blocks={p.content} /></Section>}
      {p.problem && <Section title={l.problem}><Prose text={p.problem} /></Section>}
      {p.solution && <Section title={l.solution}><Prose text={p.solution} /></Section>}
      {p.features.length > 0 && <Section title={l.features} wide><List items={p.features} /></Section>}
      {p.responsibilities.length > 0 && <Section title={l.responsibilities} wide><List items={p.responsibilities} /></Section>}
      {p.technologies.length > 0 && (
        <Section title={l.technologies} wide>
          <ul className="flex flex-wrap gap-2">
            {p.technologies.map((tech) => <li key={tech}><Badge className="px-3 py-1.5 text-sm"><bdi>{tech}</bdi></Badge></li>)}
          </ul>
        </Section>
      )}
      {p.process.length > 0 && <Section title={l.process}><ProcessLine steps={p.process.map((text) => ({ title: "", text }))} /></Section>}
      {challenges.length > 0 && (
        <Section title={l.challenges} wide>
          <ul className="space-y-4">
            {challenges.map((c, i) => (
              <li key={i} className="grid gap-4 rounded-card border bg-surface p-6 md:grid-cols-2 md:gap-8">
                <p className="font-medium leading-relaxed">{c.challenge}</p>
                <p className="leading-relaxed text-muted">{c.solution}</p>
              </li>
            ))}
          </ul>
        </Section>
      )}
      {p.gallery.length > 0 && (
        <Section title={l.gallery} wide>
          <Gallery images={p.gallery} title={l.gallery} rtl={locale === "ar"}
            labels={{ open: p.gallery.map((_, i) => l.openImage(i + 1)), close: l.closeImage, next: l.next, previous: l.previous }} />
        </Section>
      )}
      {related.length > 0 && (
        <section className="border-t pt-10 lg:pt-14">
          <h2 className="type-title">{l.related}</h2>
          <ul className="mt-8 grid gap-6 sm:grid-cols-2 lg:grid-cols-3">
            {related.map((r) => <li key={r.id}><ProjectCard project={r} locale={locale} labels={cardLabels(t)} heading="h3" /></li>)}
          </ul>
        </section>
      )}
    </article>
  );
}
