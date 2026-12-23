import type { Locale } from "./config";
import { ar } from "./ar";
import { en } from "./en";

export type { Dictionary } from "./en";
export const getDictionary = (locale: Locale) => (locale === "ar" ? ar : en);
