"use client";
import { AnimatePresence, motion } from "framer-motion";
import { Search, Star } from "lucide-react";
import { useDeferredValue, useState } from "react";
import { Button } from "@/components/ui/button";
import { Input, Select } from "@/components/ui/input";
import type { Locale } from "@/i18n/config";
import type { ProjectCard as Project } from "@/lib/content";
import { cn } from "@/lib/utils";
import { ProjectCard } from "./project-card";

export type Filters = { q: string; category: string; tech: string; featured: boolean };
type Labels = Omit<Parameters<typeof ProjectCard>[0]["labels"], never> & {
  search: string; category: string; technology: string; allCategories: string; allTechnologies: string;
  featuredOnly: string; clear: string; noMatch: string; counts: string[];
};

const fold = (s: string) => s.normalize("NFKD").replace(/[\u0300-\u036f\u064b-\u065f]/g, "").replace(/[أإآ]/g, "ا").toLowerCase();

export function ProjectExplorer({ projects, locale, labels, initial }: {
  projects: Project[]; locale: Locale; labels: Labels; initial: Filters;
}) {
  const [filters, setFilters] = useState(initial);
  const query = fold(useDeferredValue(filters.q).trim());

  const update = (patch: Partial<Filters>) => {
    const next = { ...filters, ...patch };
    setFilters(next);
    // Keeps the address shareable without reloading the page.
    const params = new URLSearchParams();
    if (next.q.trim()) params.set("q", next.q.trim());
    if (next.category) params.set("category", next.category);
    if (next.tech) params.set("tech", next.tech);
    if (next.featured) params.set("featured", "1");
    window.history.replaceState(null, "", params.size ? `?${params}` : window.location.pathname);
  };

  const categories = [...new Map(projects.flatMap((p) => (p.category ? [[p.category.slug, p.category.name]] : []))).entries()];
  const technologies = [...new Set(projects.flatMap((p) => p.technologies))].sort((a, b) => a.localeCompare(b));
  const shown = projects.filter(
    (p) =>
      (!filters.category || p.category?.slug === filters.category) &&
      (!filters.tech || p.technologies.includes(filters.tech)) &&
      (!filters.featured || p.featured) &&
      (!query || fold([p.title, p.summary, p.category?.name ?? "", ...p.technologies].join(" ")).includes(query)),
  );
  const filtered = Boolean(filters.q || filters.category || filters.tech || filters.featured);

  return (
    <>
      <div role="search" className="grid gap-3 sm:grid-cols-2 lg:grid-cols-[1.6fr_1fr_1fr_auto]">
        <div className="relative sm:col-span-2 lg:col-span-1">
          <Search aria-hidden className="pointer-events-none absolute inset-s-3.5 top-1/2 size-4 -translate-y-1/2 text-muted" />
          <Input type="search" value={filters.q} onChange={(e) => update({ q: e.target.value })} aria-label={labels.search} placeholder={labels.search} className="ps-10" />
        </div>
        <Select value={filters.category} onChange={(e) => update({ category: e.target.value })} aria-label={labels.category}>
          <option value="">{labels.allCategories}</option>
          {categories.map(([slug, name]) => <option key={slug} value={slug}>{name}</option>)}
        </Select>
        <Select value={filters.tech} onChange={(e) => update({ tech: e.target.value })} aria-label={labels.technology}>
          <option value="">{labels.allTechnologies}</option>
          {technologies.map((tech) => <option key={tech}>{tech}</option>)}
        </Select>
        <Button variant="outline" aria-pressed={filters.featured} onClick={() => update({ featured: !filters.featured })} className={cn("sm:col-span-2 lg:col-span-1", filters.featured && "border-brand bg-tint text-brand")}>
          <Star className={cn(filters.featured && "fill-current")} />
          {labels.featuredOnly}
        </Button>
      </div>

      <div className="mt-6 flex min-h-9 items-center gap-4">
        <p role="status" className="text-sm text-muted">{labels.counts[shown.length]}</p>
        {filtered && <Button variant="link" size="sm" className="px-0" onClick={() => update({ q: "", category: "", tech: "", featured: false })}>{labels.clear}</Button>}
      </div>

      {shown.length === 0 ? (
        <p className="mt-4 rounded-card border border-dashed px-6 py-16 text-center text-muted">{labels.noMatch}</p>
      ) : (
        <ul className="mt-4 grid gap-6 sm:grid-cols-2 lg:grid-cols-3">
          <AnimatePresence initial={false} mode="popLayout">
            {shown.map((p) => (
              <motion.li key={p.id} layout initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} transition={{ duration: 0.22 }}>
                <ProjectCard project={p} locale={locale} labels={labels} />
              </motion.li>
            ))}
          </AnimatePresence>
        </ul>
      )}
    </>
  );
}
