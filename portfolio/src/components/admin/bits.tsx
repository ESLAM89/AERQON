"use client";
import { useSyncExternalStore } from "react";
import { AlertDialog as A } from "radix-ui";
import { Button } from "@/components/ui/button";
import { useAdminI18n } from "@/hooks/use-admin";
import { intl } from "@/i18n/config";

const noop = () => () => {};

/** Server renders UTC, then the reader's own time zone takes over without a hydration mismatch. */
export function LocalTime({ value, withTime }: { value: string; withTime?: boolean }) {
  const { locale } = useAdminI18n();
  const mounted = useSyncExternalStore(noop, () => true, () => false);
  const text = new Intl.DateTimeFormat(intl(locale), {
    dateStyle: "medium", timeStyle: withTime ? "short" : undefined, timeZone: mounted ? undefined : "UTC",
  }).format(new Date(value));
  return <time dateTime={value} className="whitespace-nowrap">{text}</time>;
}

export function ConfirmDialog({ open, onOpenChange, title, text, confirmLabel, pending, disabled, onConfirm, children }: {
  open: boolean; onOpenChange: (open: boolean) => void; title: string; text: string; confirmLabel: string;
  pending?: boolean; disabled?: boolean; onConfirm: () => void; children?: React.ReactNode;
}) {
  const { t } = useAdminI18n();
  return (
    <A.Root open={open} onOpenChange={onOpenChange}>
      <A.Portal>
        <A.Overlay className="fixed inset-0 z-50 bg-navy/55" />
        <A.Content className="fixed inset-x-0 bottom-0 z-50 rounded-t-card bg-surface p-6 shadow-2xl focus:outline-none sm:inset-auto sm:top-1/2 sm:left-1/2 sm:w-full sm:max-w-md sm:-translate-x-1/2 sm:-translate-y-1/2 sm:rounded-card">
          <A.Title className="type-heading">{title}</A.Title>
          <A.Description className="mt-2 leading-relaxed text-muted">{text}</A.Description>
          {children && <div className="mt-4">{children}</div>}
          <div className="mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
            <A.Cancel asChild><Button variant="outline">{t("cancel")}</Button></A.Cancel>
            <Button variant="danger" disabled={pending || disabled} onClick={onConfirm}>{confirmLabel}</Button>
          </div>
        </A.Content>
      </A.Portal>
    </A.Root>
  );
}

export function PageTitle({ title, children }: { title: string; children?: React.ReactNode }) {
  return (
    <div className="mb-6 flex flex-wrap items-center justify-between gap-3">
      <h1 className="text-2xl font-semibold tracking-tight rtl:tracking-normal">{title}</h1>
      {children && <div className="flex flex-wrap gap-2">{children}</div>}
    </div>
  );
}

export function EmptyState({ children }: { children: React.ReactNode }) {
  return <div className="rounded-card border border-dashed bg-surface px-6 py-16 text-center text-muted">{children}</div>;
}
