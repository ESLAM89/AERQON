"use client";
import {
  ExternalLink, FolderKanban, Images, Inbox, Languages, LayoutDashboard, LogOut, Menu, MessageSquareQuote, Phone, Settings, Shapes, Tags, UserRound, Wrench, type LucideIcon,
} from "lucide-react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent } from "@/components/ui/dialog";
import { useAdminI18n } from "@/hooks/use-admin";
import type { AdminKey } from "@/i18n/admin";
import { ADMIN_LOCALE_COOKIE } from "@/i18n/config";
import { signOut } from "@/services/admin/session";

type Item = { href: string; label: AdminKey; icon: LucideIcon };
const groups: { label?: AdminKey; items: Item[] }[] = [
  { items: [{ href: "/admin", label: "overview", icon: LayoutDashboard }] },
  { label: "groupContent", items: [
    { href: "/admin/projects", label: "projects", icon: FolderKanban },
    { href: "/admin/categories", label: "categories", icon: Tags },
    { href: "/admin/services", label: "services", icon: Wrench },
    { href: "/admin/skills", label: "skills", icon: Shapes },
    { href: "/admin/media", label: "media", icon: Images },
  ] },
  { label: "groupClients", items: [
    { href: "/admin/inquiries", label: "inquiries", icon: Inbox },
    { href: "/admin/testimonials", label: "testimonials", icon: MessageSquareQuote },
  ] },
  { label: "groupSite", items: [
    { href: "/admin/about", label: "about", icon: UserRound },
    { href: "/admin/contact", label: "contact", icon: Phone },
    { href: "/admin/settings", label: "settings", icon: Settings },
  ] },
];
const tabs: Item[] = [
  { href: "/admin", label: "overview", icon: LayoutDashboard },
  { href: "/admin/projects", label: "projects", icon: FolderKanban },
  { href: "/admin/inquiries", label: "inquiries", icon: Inbox },
  { href: "/admin/media", label: "mediaShort", icon: Images },
];

export function LanguageButton({ className }: { className?: string }) {
  const { locale, t } = useAdminI18n();
  const other = locale === "ar" ? "en" : "ar";
  return (
    <Button
      variant="ghost" lang={other} className={className}
      onClick={() => {
        document.cookie = `${ADMIN_LOCALE_COOKIE}=${other}; path=/admin; max-age=31536000; samesite=lax`;
        window.location.reload();
      }}
    >
      <Languages />{t("otherLanguage")}
    </Button>
  );
}

export function AdminShell({ email, unread, children }: { email: string; unread: number; children: React.ReactNode }) {
  const { t } = useAdminI18n();
  const pathname = usePathname();
  const [menu, setMenu] = useState(false);
  const active = (href: string) => (href === "/admin" ? pathname === href : pathname.startsWith(href));
  const badge = unread > 0 && <span className="ms-auto grid h-5 min-w-5 place-items-center rounded-full bg-brand px-1.5 text-xs font-semibold text-white tabular-nums">{unread}</span>;

  const navigation = (
    <nav aria-label={t("dashboard")} className="space-y-5">
      {groups.map((g, i) => (
        <div key={i}>
          {g.label && <p className="mb-1 px-3 text-xs font-medium text-muted">{t(g.label)}</p>}
          <ul className="space-y-0.5">
            {g.items.map(({ href, label, icon: ItemIcon }) => (
              <li key={href}>
                <Link href={href} onClick={() => setMenu(false)} aria-current={active(href) ? "page" : undefined} className="flex h-11 items-center gap-3 rounded-control px-3 text-sm font-medium text-ink/80 transition-colors hover:bg-ink/5 aria-[current=page]:bg-tint aria-[current=page]:text-brand lg:h-10">
                  <ItemIcon className="size-4.5" />{t(label)}{href === "/admin/inquiries" && badge}
                </Link>
              </li>
            ))}
          </ul>
        </div>
      ))}
    </nav>
  );
  const account = (
    <div className="space-y-1 border-t pt-3">
      <p className="truncate px-3 text-xs text-muted"><bdi>{email}</bdi></p>
      <form action={signOut}><Button type="submit" variant="ghost" className="w-full justify-start px-3"><LogOut className="rtl:-scale-x-100" />{t("signOut")}</Button></form>
    </div>
  );

  return (
    <div className="lg:grid lg:min-h-dvh lg:grid-cols-[15.5rem_1fr]">
      <a href="#content" className="fixed inset-s-4 top-3 z-60 -translate-y-24 rounded-control bg-navy px-4 py-3 text-sm font-medium text-white focus:translate-y-0">{t("skip")}</a>
      <aside className="sticky top-0 hidden h-dvh flex-col gap-4 overflow-y-auto border-e bg-surface p-4 lg:flex">
        <Link href="/admin" className="px-3 pt-2 pb-3 font-bold tracking-tight text-navy" dir="ltr">ESLAM HESSEN</Link>
        <div className="flex-1">{navigation}</div>
        {account}
      </aside>

      <div className="min-w-0">
        <header className="sticky top-0 z-30 flex h-16 items-center justify-between gap-2 border-b bg-canvas px-4 sm:px-6 lg:px-8">
          <Link href="/admin" className="font-bold tracking-tight text-navy lg:invisible" dir="ltr">ESLAM HESSEN</Link>
          <div className="flex">
            <LanguageButton className="px-3" />
            <Button asChild variant="ghost" className="px-3"><a href="/" target="_blank" rel="noopener" aria-label={t("viewSite")}><ExternalLink className="rtl:-scale-x-100" /><span className="max-sm:hidden">{t("viewSite")}</span></a></Button>
          </div>
        </header>
        <main id="content" tabIndex={-1} className="mx-auto max-w-6xl px-4 pt-6 pb-28 focus:outline-none sm:px-6 lg:px-8 lg:pb-12">{children}</main>
      </div>

      <nav aria-label={t("more")} className="fixed inset-x-0 bottom-0 z-30 grid grid-cols-5 border-t bg-surface pb-[env(safe-area-inset-bottom)] lg:hidden">
        {tabs.map(({ href, label, icon: ItemIcon }) => (
          <Link key={href} href={href} aria-current={active(href) ? "page" : undefined} className="relative flex h-16 flex-col items-center justify-center gap-1 text-[0.6875rem] font-medium text-muted aria-[current=page]:text-brand">
            <ItemIcon className="size-5.5" />{t(label)}
            {href === "/admin/inquiries" && unread > 0 && <span className="absolute top-1.5 inset-s-[calc(50%+0.35rem)] grid h-4.5 min-w-4.5 place-items-center rounded-full bg-brand px-1 text-[0.625rem] font-semibold text-white">{unread}</span>}
          </Link>
        ))}
        <button type="button" onClick={() => setMenu(true)} className="flex h-16 flex-col items-center justify-center gap-1 text-[0.6875rem] font-medium text-muted"><Menu className="size-5.5" />{t("more")}</button>
      </nav>
      <Dialog open={menu} onOpenChange={setMenu}>
        <DialogContent title={t("dashboard")} closeLabel={t("close")}>
          <div className="space-y-4 overflow-y-auto p-4 pb-[max(1rem,env(safe-area-inset-bottom))]">{navigation}{account}</div>
        </DialogContent>
      </Dialog>
    </div>
  );
}
