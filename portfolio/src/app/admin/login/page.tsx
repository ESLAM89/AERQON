import { redirect } from "next/navigation";
import { LoginForm } from "@/components/admin/login-form";
import { LanguageButton } from "@/components/admin/shell";
import { getAdminI18n } from "@/i18n/admin-server";
import { getAdmin } from "@/lib/auth/admin";
import { isConfigured } from "@/lib/env";

export default async function LoginPage() {
  const { t } = await getAdminI18n();
  if (isConfigured && (await getAdmin())) redirect("/admin");
  return (
    <main className="grid min-h-dvh place-items-center px-4 py-12">
      <div className="w-full max-w-sm">
        <p dir="ltr" className="font-bold tracking-tight text-navy rtl:text-right">ESLAM HESSEN</p>
        <h1 className="type-title mt-3 text-[1.75rem]">{t("loginTitle")}</h1>
        {isConfigured ? <LoginForm /> : <p className="mt-6 text-muted">{t("notConfigured")}</p>}
        <LanguageButton className="mt-6 -ms-4" />
      </div>
    </main>
  );
}
