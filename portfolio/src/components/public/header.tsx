"use client";
import { AnimatePresence, motion, useReducedMotion } from "framer-motion";
import { Languages, Menu, X } from "lucide-react";
import Image from "next/image";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { buttonVariants } from "@/components/ui/button";
import { LOCALE_COOKIE, type Locale } from "@/i18n/config";
import { cn } from "@/lib/utils";

type Props = {
  locale: Locale;
  name: string;
  logo: { url: string; width: number | null; height: number | null } | null;
  links: { href: string; label: string }[];
  labels: { menu: string; close: string; main: string; language: string; discuss: string };
  showLanguage: boolean;
};

export function Header({ locale, name, logo, links, labels, showLanguage }: Props) {
  const pathname = usePathname();
  // Remembers the page the menu was opened on, so navigating closes it.
  const [openOn, setOpenOn] = useState<string | null>(null);
  const open = openOn === pathname;
  const toggle = useRef<HTMLButtonElement>(null);
  const still = useReducedMotion();
  const other: Locale = locale === "ar" ? "en" : "ar";
  const otherPath = pathname.replace(/^\/(en|ar)(?=\/|$)/, `/${other}`);

  useEffect(() => {
    if (!open) return;
    document.body.style.overflow = "hidden";
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      setOpenOn(null);
      toggle.current?.focus();
    };
    window.addEventListener("keydown", onKey);
    return () => {
      document.body.style.overflow = "";
      window.removeEventListener("keydown", onKey);
    };
  }, [open]);

  const remember = () => {
    document.cookie = `${LOCALE_COOKIE}=${other}; path=/; max-age=31536000; samesite=lax`;
  };
  const isActive = (href: string) => (href === `/${locale}` ? pathname === href : pathname.startsWith(href));

  const language = showLanguage && (
    // A full page load: the document's language and direction change with it.
    <a
      href={otherPath}
      lang={other}
      hrefLang={other}
      onClick={remember}
      className="inline-flex h-11 items-center gap-2 rounded-control px-3 text-sm font-medium text-ink hover:bg-ink/6"
    >
      <Languages aria-hidden className="size-4 text-muted" />
      {labels.language}
    </a>
  );

  return (
    <header className="sticky top-0 z-40 border-b bg-canvas/95 supports-backdrop-filter:bg-canvas/88 supports-backdrop-filter:backdrop-blur-sm">
      <div className="shell flex h-17 items-center gap-6">
        <Link href={`/${locale}`} className="me-auto flex min-h-11 items-center rounded-control">
          {logo ? (
            <Image src={logo.url} alt={name} width={logo.width ?? 160} height={logo.height ?? 40} className="h-9 w-auto" priority />
          ) : (
            <span className="text-[1.0625rem] font-bold tracking-tight text-navy">{name}</span>
          )}
        </Link>
        <nav aria-label={labels.main} className="hidden items-center gap-1 lg:flex">
          {links.map((l) => (
            <Link
              key={l.href}
              href={l.href}
              aria-current={isActive(l.href) ? "page" : undefined}
              className="rounded-control px-3 py-2.5 text-sm font-medium text-muted transition-colors hover:text-ink aria-[current=page]:text-brand"
            >
              {l.label}
            </Link>
          ))}
        </nav>
        <div className="flex items-center gap-1">
          {language}
          <Link href={`/${locale}/contact`} className={cn(buttonVariants({ variant: "navy" }), "ms-1 hidden xl:inline-flex")}>
            {labels.discuss}
          </Link>
          <button
            ref={toggle}
            type="button"
            className="-me-2 grid size-11 place-items-center rounded-control hover:bg-ink/6 lg:hidden"
            aria-expanded={open}
            aria-controls="mobile-menu"
            aria-label={open ? labels.close : labels.menu}
            onClick={() => setOpenOn(open ? null : pathname)}
          >
            {open ? <X className="size-6" /> : <Menu className="size-6" />}
          </button>
        </div>
      </div>
      <AnimatePresence>
        {open && (
          <motion.div
            id="mobile-menu"
            initial={still ? false : { opacity: 0, y: -8 }}
            animate={{ opacity: 1, y: 0 }}
            exit={still ? undefined : { opacity: 0, y: -8 }}
            transition={{ duration: 0.18 }}
            className="absolute inset-x-0 top-full h-[calc(100dvh-4.25rem)] overflow-y-auto border-t bg-canvas lg:hidden"
          >
            <nav aria-label={labels.main} className="shell flex flex-col py-4">
              {links.map((l) => (
                <Link
                  key={l.href}
                  href={l.href}
                  aria-current={isActive(l.href) ? "page" : undefined}
                  className="border-b py-4 text-xl font-semibold aria-[current=page]:text-brand"
                >
                  {l.label}
                </Link>
              ))}
              <Link href={`/${locale}/contact`} className={cn(buttonVariants({ size: "lg" }), "mt-8")}>
                {labels.discuss}
              </Link>
            </nav>
          </motion.div>
        )}
      </AnimatePresence>
    </header>
  );
}
