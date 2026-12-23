"use client";
import { useRouter } from "next/navigation";
import { createContext, useCallback, useContext, useMemo, useState } from "react";
import { toast } from "sonner";
import { adminT, type AdminT } from "@/i18n/admin";
import type { Locale } from "@/i18n/config";
import type { ActionResult } from "@/lib/auth/action";

const Context = createContext<{ locale: Locale; t: AdminT } | null>(null);

export function AdminI18nProvider({ locale, children }: { locale: Locale; children: React.ReactNode }) {
  const value = useMemo(() => ({ locale, t: adminT(locale) }), [locale]);
  return <Context value={value}>{children}</Context>;
}
export function useAdminI18n() {
  const value = useContext(Context);
  if (!value) throw new Error("AdminI18nProvider is missing");
  return value;
}

/** Runs a server action and reports the outcome in a toast. Resolves to the result. */
export function useAction() {
  const { t } = useAdminI18n();
  const router = useRouter();
  const [pending, setPending] = useState(false);
  const run = useCallback(
    async <T,>(action: () => Promise<ActionResult<T>>, success?: string): Promise<ActionResult<T>> => {
      setPending(true);
      const result = await action().catch((): ActionResult<T> => ({ ok: false, error: "server" }));
      setPending(false);
      if (result.ok) {
        if (success) toast.success(success);
      } else {
        toast.error(t(`err_${result.error}`));
        if (result.error === "unauthorized") router.push("/admin/login");
      }
      return result;
    },
    [t, router],
  );
  return { run, pending };
}
