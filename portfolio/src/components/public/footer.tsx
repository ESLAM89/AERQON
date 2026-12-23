import { Mail } from "lucide-react";
import Link from "next/link";
import { BrandIcon } from "@/components/shared/brand-icons";
import type { Dictionary } from "@/i18n";
import type { Locale } from "@/i18n/config";
import type { SiteSettings } from "@/lib/content";
import type { Platform } from "@/lib/validations/settings";

export function Footer({ locale, t, settings, links, social }: {
  locale: Locale;
  t: Dictionary;
  settings: SiteSettings;
  links: { href: string; label: string }[];
  social: { platform: Platform; url: string }[];
}) {
  const text = settings.text[locale];
  const item = "inline-flex min-h-9 items-center gap-2.5 text-sm text-white/75 transition-colors hover:text-white";
  return (
    <footer className="mt-auto bg-navy text-white [&_:focus-visible]:outline-sky">
      <div className="shell grid gap-12 py-14 sm:grid-cols-2 lg:grid-cols-[1.6fr_1fr_1fr_1fr]">
        <div className="max-w-sm">
          <p className="text-lg font-bold">{text.site_name}</p>
          <p className="mt-1 text-sm text-white/75">{text.professional_title}</p>
          {text.footer_text && <p className="mt-5 text-sm leading-relaxed text-white/75">{text.footer_text}</p>}
        </div>
        <nav aria-label={t.footer.pages}>
          <h2 className="text-sm font-semibold">{t.footer.pages}</h2>
          <ul className="mt-3">
            {links.map((l) => (
              <li key={l.href}><Link href={l.href} className={item}>{l.label}</Link></li>
            ))}
          </ul>
        </nav>
        <div>
          <h2 className="text-sm font-semibold">{t.footer.contact}</h2>
          <ul className="mt-3">
            <li><Link href={`/${locale}/contact`} className={item}>{t.cta.discuss}</Link></li>
            {settings.email && (
              <li><a href={`mailto:${settings.email}`} className={item}><Mail aria-hidden className="size-4" /><bdi className="break-all">{settings.email}</bdi></a></li>
            )}
            {settings.whatsapp && (
              <li><a href={`https://wa.me/${settings.whatsapp}`} target="_blank" rel="noopener noreferrer" className={item}><BrandIcon name="whatsapp" className="size-4" /><bdi dir="ltr">+{settings.whatsapp}</bdi></a></li>
            )}
          </ul>
        </div>
        {social.length > 0 && (
          <div>
            <h2 className="text-sm font-semibold">{t.footer.follow}</h2>
            <ul className="mt-3">
              {social.map((s) => (
                <li key={s.platform}>
                  <a href={s.url} target="_blank" rel="noopener noreferrer me" className={item}>
                    <BrandIcon name={s.platform} className="size-4" />{t.platforms[s.platform]}
                  </a>
                </li>
              ))}
            </ul>
          </div>
        )}
      </div>
      <div className="border-t border-white/12">
        <p className="shell py-6 text-sm text-white/65">
          © {new Date().getFullYear()} {text.site_name}. {t.footer.rights}
        </p>
      </div>
    </footer>
  );
}
