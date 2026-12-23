"use client";
import { useRef } from "react";
import type { FieldValues } from "react-hook-form";
import { Button } from "@/components/ui/button";
import { Input, Label } from "@/components/ui/input";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import { localeNames, locales } from "@/i18n/config";
import { aboutSchema, availabilities, contactSchema, siteSchema } from "@/lib/validations/settings";
import { saveAbout, saveContact, saveSite } from "@/services/admin/content";
import { changePassword } from "@/services/admin/session";
import { EntityForm } from "./entity-form";

export function AboutForm({ values }: { values: FieldValues }) {
  const { t } = useAdminI18n();
  const long = (name: string, label: string) => ({ type: "textarea" as const, name, label, localized: true, optional: true, rows: 5 });
  return (
    <EntityForm schema={aboutSchema} defaults={values} submit={saveAbout} localizedUnder="content"
      groups={[
        { title: t("biography"), fields: [long("about_introduction", t("introduction")), long("about_background", t("background")), long("about_philosophy", t("philosophy")), long("about_expertise", t("expertise")), long("about_business", t("business"))] },
        { title: t("workingProcess"), fields: [{ type: "steps", name: "process", label: t("step"), localized: true, optional: true }] },
        { title: t("highlights"), fields: [{ type: "lines", name: "highlights", label: t("highlights"), hint: t("onePerLine"), localized: true, optional: true }] },
      ]}
      aside={[
        { title: t("availability"), fields: [
          { type: "select", name: "availability", label: t("status"), options: availabilities.map((value) => ({ value, label: t(value) })) },
          { type: "text", name: "availability_note", label: t("availabilityNote"), hint: t("availabilityNoteHint"), localized: true, optional: true },
        ] },
        { title: t("profileFiles"), fields: [
          { type: "media", name: "profile_image", label: t("profileImage"), hint: t("profileImageHint"), optional: true, kind: "image", folder: "profile" },
          { type: "media", name: "cv_en", label: t("cvEn"), optional: true, kind: "document", folder: "documents" },
          { type: "media", name: "cv_ar", label: t("cvAr"), optional: true, kind: "document", folder: "documents" },
        ] },
      ]}
    />
  );
}

export function ContactSettingsForm({ values }: { values: FieldValues }) {
  const { t } = useAdminI18n();
  const link = (platform: string, label: string) => [
    { type: "url" as const, name: `links.${platform}.url`, label, optional: true },
    { type: "switch" as const, name: `links.${platform}.is_visible`, label: `${t("shown")}: ${label}` },
  ];
  return (
    <EntityForm schema={contactSchema} defaults={values} submit={saveContact} groups={[
      { title: t("directContact"), fields: [
        { type: "email", name: "contact_email", label: t("email"), optional: true },
        { type: "tel", name: "whatsapp_number", label: t("whatsappNumber"), hint: t("whatsappHint"), optional: true },
        { type: "switch", name: "contact_form_enabled", label: t("contactForm"), hint: t("contactFormHint") },
      ] },
      { title: t("social"), hint: t("socialHint"), fields: [...link("linkedin", "LinkedIn"), ...link("github", "GitHub"), ...link("facebook", "Facebook"), ...link("instagram", "Instagram"), ...link("website", "Website")] },
    ]} />
  );
}

export function SiteForm({ values }: { values: FieldValues }) {
  const { t } = useAdminI18n();
  const image = (name: string, label: string, hint?: string) => ({ type: "media" as const, name, label, hint, optional: true, kind: "image" as const, folder: "brand" as const });
  return (
    <EntityForm schema={siteSchema} defaults={values} submit={saveSite} localizedUnder="content"
      groups={[
        { title: t("identity"), hint: t("movedContact"), fields: [
          { type: "text", name: "site_name", label: t("siteName"), localized: true },
          { type: "text", name: "professional_title", label: t("professionalTitle"), localized: true },
          { type: "text", name: "tagline", label: t("tagline"), localized: true, optional: true },
        ] },
        { title: t("homePage"), fields: [
          { type: "text", name: "hero_headline", label: t("heroHeadline"), localized: true },
          { type: "textarea", name: "hero_description", label: t("heroDescription"), localized: true, optional: true },
          { type: "textarea", name: "home_intro", label: t("homeIntro"), localized: true, optional: true },
        ] },
        { title: t("seo"), fields: [
          { type: "text", name: "seo_title", label: t("seoTitle"), localized: true, optional: true },
          { type: "textarea", name: "seo_description", label: t("seoDescription"), localized: true, optional: true, rows: 3 },
          image("og_image", t("ogImage"), t("ogImageHint")),
          { type: "text", name: "ga_id", label: t("analytics"), optional: true, ltr: true },
        ] },
        { title: t("footerAndStatus"), fields: [
          { type: "textarea", name: "footer_text", label: t("footerText"), localized: true, optional: true, rows: 2 },
          { type: "switch", name: "maintenance_mode", label: t("maintenance"), hint: t("maintenanceHint") },
          { type: "textarea", name: "maintenance_message", label: t("maintenanceMessage"), localized: true, optional: true, rows: 2 },
        ] },
      ]}
      aside={[
        { title: t("logo"), fields: [image("logo", t("logo")), image("favicon", t("favicon"), t("faviconHint"))] },
        { title: t("languages"), fields: [
          { type: "languages", name: "enabled_locales", label: t("availableLanguages") },
          { type: "select", name: "default_locale", label: t("defaultLanguage"), options: locales.map((value) => ({ value, label: localeNames[value] })) },
        ] },
        { title: t("colors"), fields: [
          { type: "color", name: "primary_color", label: t("primaryColor") }, { type: "color", name: "secondary_color", label: t("secondaryColor") }, { type: "color", name: "accent_color", label: t("accentColor") },
        ] },
      ]}
    />
  );
}

export function PasswordForm() {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  const form = useRef<HTMLFormElement>(null);
  return (
    <form ref={form} className="mt-8 rounded-card border bg-surface p-5 sm:p-6" onSubmit={async (e) => {
      e.preventDefault();
      const data = new FormData(e.currentTarget);
      if ((await run(() => changePassword({ current: String(data.get("current")), next: String(data.get("next")) }), t("passwordChanged"))).ok) form.current?.reset();
    }}>
      <h2 className="font-semibold">{t("security")}</h2>
      <div className="mt-5 grid gap-5 sm:grid-cols-2">
        <div><Label htmlFor="current">{t("currentPassword")}</Label><Input id="current" name="current" type="password" dir="ltr" required autoComplete="current-password" className="mt-2" /></div>
        <div><Label htmlFor="next">{t("newPassword")}</Label><Input id="next" name="next" type="password" dir="ltr" required minLength={12} autoComplete="new-password" aria-describedby="next-hint" className="mt-2" /><p id="next-hint" className="mt-1.5 text-sm text-muted">{t("passwordHint")}</p></div>
      </div>
      <Button type="submit" variant="outline" className="mt-5" disabled={pending}>{t("changePassword")}</Button>
    </form>
  );
}
