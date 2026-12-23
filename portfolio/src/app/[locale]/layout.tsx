import type { Metadata, Viewport } from "next";
import { redirect } from "next/navigation";
import Script from "next/script";
import { Footer } from "@/components/public/footer";
import { Header } from "@/components/public/header";
import { dir } from "@/i18n/config";
import { getSettings, getSocialLinks } from "@/lib/content";
import { isConfigured, siteUrl } from "@/lib/env";
import { fontVariables } from "@/lib/fonts";
import { resolveLocale } from "@/lib/locale";
import "../globals.css";

// Pages render on the first visit, then stay cached until the dashboard changes something.
export const generateStaticParams = () => [];

export async function generateMetadata(): Promise<Metadata> {
  if (!isConfigured) return { title: "ESLAM HESSEN" };
  const settings = await getSettings();
  return {
    metadataBase: new URL(siteUrl),
    icons: { icon: settings.favicon ? { url: settings.favicon.url, type: settings.favicon.mime } : { url: "/icon.svg", type: "image/svg+xml" } },
    robots: settings.maintenance ? { index: false } : undefined,
  };
}

export async function generateViewport(): Promise<Viewport> {
  return { themeColor: isConfigured ? (await getSettings()).colors.primary : "#10243D" };
}

export default async function SiteLayout({ children, params }: LayoutProps<"/[locale]">) {
  const { locale, t } = await resolveLocale(params);
  const shell = (body: React.ReactNode, style?: React.CSSProperties) => (
    <html lang={locale} dir={dir(locale)} className={fontVariables} style={style}>
      <body className="flex min-h-dvh flex-col">{body}</body>
    </html>
  );
  if (!isConfigured) return shell(<main className="shell m-auto max-w-xl py-24 text-center type-lead">{t.setup}</main>);

  const [settings, social] = await Promise.all([getSettings(), getSocialLinks()]);
  if (!settings.enabledLocales.includes(locale)) redirect(`/${settings.defaultLocale}`);

  const text = settings.text[locale];
  const colors = {
    "--primary": settings.colors.primary,
    "--secondary": settings.colors.secondary,
    "--accent": settings.colors.accent,
  } as React.CSSProperties;

  if (settings.maintenance)
    return shell(
      <main className="m-auto max-w-xl px-6 py-24 text-center">
        <p className="text-lg font-bold text-navy">{text.site_name}</p>
        <h1 className="type-title mt-6">{t.maintenance}</h1>
        <p className="type-lead mt-4 text-muted">{text.maintenance_message}</p>
      </main>,
      colors,
    );

  const links = (["about", "projects", "services", "skills", "contact"] as const).map((key) => ({
    href: `/${locale}/${key}`,
    label: t.nav[key],
  }));
  return shell(
    <>
      <a href="#content" className="fixed inset-s-4 top-3 z-60 -translate-y-24 rounded-control bg-navy px-4 py-3 text-sm font-medium text-white focus:translate-y-0">
        {t.nav.skip}
      </a>
      <Header
        locale={locale}
        name={text.site_name}
        logo={settings.logo}
        links={[{ href: `/${locale}`, label: t.nav.home }, ...links]}
        labels={{ menu: t.nav.menu, close: t.nav.close, main: t.nav.main, language: t.nav.language, discuss: t.cta.discuss }}
        showLanguage={settings.enabledLocales.length > 1}
      />
      <main id="content" tabIndex={-1} className="focus:outline-none">{children}</main>
      <Footer locale={locale} t={t} settings={settings} links={links} social={social} />
      {settings.gaId && (
        <>
          <Script src={`https://www.googletagmanager.com/gtag/js?id=${settings.gaId}`} strategy="afterInteractive" />
          <Script id="ga" strategy="afterInteractive">
            {`window.dataLayer=window.dataLayer||[];function gtag(){dataLayer.push(arguments);}gtag('js',new Date());gtag('config','${settings.gaId}');`}
          </Script>
        </>
      )}
    </>,
    colors,
  );
}
