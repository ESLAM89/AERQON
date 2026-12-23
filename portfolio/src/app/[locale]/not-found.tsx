"use client";
import Link from "next/link";
import { useParams } from "next/navigation";
import { buttonVariants } from "@/components/ui/button";
import { ar } from "@/i18n/ar";
import { en } from "@/i18n/en";

export default function NotFound() {
  const locale = useParams().locale === "ar" ? "ar" : "en";
  const t = (locale === "ar" ? ar : en).notFound;
  return (
    <div className="shell py-28 text-center">
      <h1 className="type-title text-navy">{t.title}</h1>
      <p className="type-lead mt-4 text-muted">{t.text}</p>
      <Link href={`/${locale}`} className={`${buttonVariants({ size: "lg" })} mt-9`}>{t.home}</Link>
    </div>
  );
}
