import type { Metadata } from "next";
import { Toaster } from "sonner";
import { AdminI18nProvider } from "@/hooks/use-admin";
import { getAdminI18n } from "@/i18n/admin-server";
import { dir } from "@/i18n/config";
import { fontVariables } from "@/lib/fonts";
import "../globals.css";

export async function generateMetadata(): Promise<Metadata> {
  const { t } = await getAdminI18n();
  return { title: `${t("dashboard")} | ESLAM HESSEN`, robots: { index: false, follow: false }, icons: { icon: "/icon.svg" } };
}

export default async function AdminRootLayout({ children }: LayoutProps<"/admin">) {
  const { locale } = await getAdminI18n();
  return (
    <html lang={locale} dir={dir(locale)} className={fontVariables}>
      <body className="min-h-dvh">
        <AdminI18nProvider locale={locale}>{children}</AdminI18nProvider>
        <Toaster position="top-center" dir={dir(locale)} richColors toastOptions={{ style: { fontFamily: "inherit" } }} />
      </body>
    </html>
  );
}
