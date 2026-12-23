"use client";
import { useParams } from "next/navigation";
import { useEffect } from "react";
import { Button } from "@/components/ui/button";
import { ar } from "@/i18n/ar";
import { en } from "@/i18n/en";

export default function ErrorPage({ error, retry }: { error: unknown; retry: () => void }) {
  const t = (useParams().locale === "ar" ? ar : en).failure;
  useEffect(() => console.error(error), [error]);
  return (
    <div className="shell py-28 text-center" role="alert">
      <h1 className="type-title text-navy">{t.title}</h1>
      <p className="type-lead mt-4 text-muted">{t.text}</p>
      <Button size="lg" className="mt-9" onClick={retry}>{t.retry}</Button>
    </div>
  );
}
