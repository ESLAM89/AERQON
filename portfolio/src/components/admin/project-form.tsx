"use client";
import { Eye } from "lucide-react";
import { useRouter } from "next/navigation";
import type { FieldValues } from "react-hook-form";
import { Button } from "@/components/ui/button";
import { useAdminI18n } from "@/hooks/use-admin";
import { projectSchema, projectStatuses, publicationStatuses } from "@/lib/validations/content";
import { saveProject } from "@/services/admin/content";
import { EntityForm } from "./entity-form";

const publicationLabels = { draft: "draft", published: "published", archived: "archived" } as const;

export function ProjectForm({ values, categories }: { values: FieldValues; categories: { id: string; name: string }[] }) {
  const { t } = useAdminI18n();
  const router = useRouter();
  return (
    <EntityForm
      schema={projectSchema}
      defaults={values}
      submit={saveProject}
      savedMessage={t("projectSaved")}
      onSaved={(data) => !values.id && router.replace(`/admin/projects/${(data as { id: string }).id}`)}
      extraActions={values.id && <Button asChild variant="outline"><a href={`/admin/preview/${values.id}`} target="_blank" rel="noopener"><Eye />{t("preview")}</a></Button>}
      groups={[
        { title: t("basics"), fields: [
          { type: "text", name: "title", label: t("title"), localized: true },
          { type: "textarea", name: "short_description", label: t("shortDescription"), localized: true, rows: 3 },
          { type: "slug", name: "slug", label: t("slug"), hint: t("slugHint"), from: "translations.en.title" },
        ] },
        { title: t("images"), fields: [{ type: "gallery", name: "images", label: t("images") }] },
        { title: t("story"), fields: [
          { type: "blocks", name: "content", label: t("fullDescription"), hint: t("richHint"), localized: true, optional: true },
          { type: "textarea", name: "problem", label: t("problem"), localized: true, optional: true, rows: 5 },
          { type: "textarea", name: "solution", label: t("solution"), localized: true, optional: true, rows: 5 },
          { type: "lines", name: "features", label: t("features"), hint: t("onePerLine"), localized: true, optional: true },
        ] },
        { title: t("delivery"), fields: [
          { type: "lines", name: "responsibilities", label: t("responsibilities"), hint: t("onePerLine"), localized: true, optional: true },
          { type: "lines", name: "process", label: t("process"), hint: t("onePerLine"), localized: true, optional: true },
          { type: "challenges", name: "challenges", label: t("challenges"), localized: true, optional: true },
          { type: "text", name: "duration", label: t("duration"), localized: true, optional: true },
        ] },
        { title: t("seo"), fields: [
          { type: "text", name: "seo_title", label: t("seoTitle"), hint: t("seoTitleHint"), localized: true, optional: true },
          { type: "textarea", name: "seo_description", label: t("seoDescription"), hint: t("seoDescriptionHint"), localized: true, optional: true, rows: 3 },
        ] },
      ]}
      aside={[
        { title: t("publishing"), fields: [
          { type: "select", name: "publication", label: t("publicationStatus"), options: publicationStatuses.map((value) => ({ value, label: t(publicationLabels[value]) })) },
          { type: "switch", name: "is_featured", label: t("featured") },
          { type: "select", name: "status", label: t("projectStatus"), options: projectStatuses.map((value) => ({ value, label: t(value) })) },
          { type: "select", name: "category_id", label: t("category"), options: [{ value: "", label: t("uncategorised") }, ...categories.map((c) => ({ value: c.id, label: c.name }))] },
          { type: "text", name: "client_name", label: t("clientName"), hint: t("clientHint"), optional: true },
          { type: "lines", name: "technologies", label: t("technologies"), hint: t("onePerLine"), optional: true },
        ] },
        { title: t("links"), fields: [
          { type: "url", name: "live_url", label: t("liveUrl"), optional: true },
          { type: "url", name: "google_play_url", label: "Google Play", optional: true },
          { type: "url", name: "app_store_url", label: "App Store", optional: true },
          { type: "url", name: "github_url", label: "GitHub", optional: true },
        ] },
      ]}
    />
  );
}
