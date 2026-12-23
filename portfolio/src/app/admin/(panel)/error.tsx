"use client";
import { useEffect } from "react";
import { Button } from "@/components/ui/button";
import { useAdminI18n } from "@/hooks/use-admin";

export default function PanelError({ error, retry }: { error: unknown; retry: () => void }) {
  const { t } = useAdminI18n();
  useEffect(() => console.error(error), [error]);
  return (
    <div role="alert" className="py-24 text-center">
      <h1 className="type-heading">{t("loadFailed")}</h1>
      <Button className="mt-6" onClick={retry}>{t("retry")}</Button>
    </div>
  );
}
