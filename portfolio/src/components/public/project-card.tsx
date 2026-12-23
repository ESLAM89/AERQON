import { ArrowUpRight } from "lucide-react";
import Link from "next/link";
import { Badge } from "@/components/ui/badge";
import type { Dictionary } from "@/i18n";
import type { Locale } from "@/i18n/config";
import type { ProjectCard as Project } from "@/lib/content";
import { cn } from "@/lib/utils";
import { ProjectCover } from "./project-cover";

type Labels = { viewDetails: string; status: Dictionary["projects"]["status"]; featured: string };
export const cardLabels = (t: Dictionary): Labels => ({ viewDetails: t.cta.viewDetails, status: t.projects.status, featured: t.projects.featured });

export function ProjectCard({ project, locale, labels, wide, heading: Heading = "h2" }: {
  project: Project; locale: Locale; labels: Labels; wide?: boolean; heading?: "h2" | "h3";
}) {
  return (
    <article
      className={cn(
        "group relative flex h-full flex-col overflow-hidden rounded-card border bg-surface transition-shadow duration-300 hover:shadow-lift has-focus-visible:shadow-lift",
        wide && "lg:grid lg:grid-cols-[7fr_5fr]",
      )}
    >
      <ProjectCover
        cover={project.cover}
        title={project.title}
        slug={project.slug}
        sizes={wide ? "(min-width: 1024px) 700px, 100vw" : "(min-width: 1024px) 400px, (min-width: 640px) 50vw, 100vw"}
        className={cn("aspect-[16/10] w-full", wide && "lg:aspect-auto lg:min-h-96")}
      />
      <div className={cn("flex flex-1 flex-col p-6", wide && "lg:justify-center lg:p-10")}>
        <div className="flex items-start justify-between gap-3">
          {project.category && <span className="text-sm text-muted">{project.category.name}</span>}
          <Badge tone="brand" className="shrink-0">{labels.status[project.status]}</Badge>
        </div>
        <Heading className={cn("mt-3", wide ? "type-title" : "type-heading")}>
          {/* The whole card is the target; the link text stays the project's name. */}
          <Link href={`/${locale}/projects/${project.slug}`} className="after:absolute after:inset-0 after:rounded-card focus-visible:outline-none focus-visible:after:outline-2 focus-visible:after:outline-brand">
            {project.title}
          </Link>
        </Heading>
        <p className={cn("mt-2 leading-relaxed text-muted", wide && "type-lead mt-4")}>{project.summary}</p>
        {project.technologies.length > 0 && (
          <ul className="mt-5 flex flex-wrap gap-1.5">
            {project.technologies.slice(0, 5).map((tech) => (
              <li key={tech}><Badge><bdi>{tech}</bdi></Badge></li>
            ))}
          </ul>
        )}
        <span aria-hidden className="mt-auto flex items-center gap-1.5 pt-6 text-sm font-medium text-brand">
          {labels.viewDetails}
          <ArrowUpRight className="size-4 transition-transform duration-300 group-hover:-translate-y-0.5 group-hover:translate-x-0.5 rtl:-scale-x-100 rtl:group-hover:-translate-x-0.5" />
        </span>
      </div>
    </article>
  );
}
