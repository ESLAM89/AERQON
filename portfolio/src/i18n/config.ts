export const locales = ["en", "ar"] as const;
export type Locale = (typeof locales)[number];
export const LOCALE_COOKIE = "locale";
export const ADMIN_LOCALE_COOKIE = "admin-locale";
export const isLocale = (value: unknown): value is Locale => locales.includes(value as Locale);
export const dir = (locale: Locale) => (locale === "ar" ? "rtl" : "ltr");
export const localeNames: Record<Locale, string> = { en: "English", ar: "العربية" };
/** Latin digits in both languages, as used in Gulf and Egyptian business software. */
export const intl = (locale: Locale) => (locale === "ar" ? "ar-EG-u-nu-latn" : "en-GB");
