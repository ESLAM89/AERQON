import type { Locale } from "@/i18n/config";

/** Rows per language -> { en, ar } holding exactly the keys the form edits. */
export function translationsOf<T extends object>(rows: ({ locale: string } & Partial<T>)[], blank: T): Record<Locale, T> {
  const one = (locale: Locale) => {
    const row = rows.find((r) => r.locale === locale);
    return Object.fromEntries(Object.entries(blank).map(([key, empty]) => [key, row?.[key as keyof T] ?? empty])) as T;
  };
  return { en: one("en"), ar: one("ar") };
}
