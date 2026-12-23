"use client";
import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Input, Label } from "@/components/ui/input";
import { useAdminI18n } from "@/hooks/use-admin";
import { signIn } from "@/services/admin/session";

export function LoginForm() {
  const { t } = useAdminI18n();
  const [error, setError] = useState<string | null>(null);
  const [pending, setPending] = useState(false);

  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const data = new FormData(e.currentTarget);
    setPending(true);
    setError(null);
    const result = await signIn({ email: String(data.get("email")), password: String(data.get("password")) });
    // On success the action redirects and nothing comes back.
    if (result && !result.ok) {
      setError(t(`err_${result.error}`));
      setPending(false);
    }
  }
  return (
    <form method="post" onSubmit={submit} className="mt-8 space-y-5">
      <div><Label htmlFor="email">{t("email")}</Label><Input id="email" name="email" type="email" dir="ltr" required autoComplete="username" className="mt-2" /></div>
      <div><Label htmlFor="password">{t("password")}</Label><Input id="password" name="password" type="password" dir="ltr" required autoComplete="current-password" className="mt-2" /></div>
      {error && <p role="alert" className="rounded-control bg-danger/8 px-3.5 py-3 text-sm text-danger">{error}</p>}
      <Button type="submit" size="lg" disabled={pending} className="w-full">{pending ? t("signingIn") : t("signIn")}</Button>
    </form>
  );
}
