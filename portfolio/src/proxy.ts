import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { isLocale, LOCALE_COOKIE, type Locale } from "@/i18n/config";
import { isConfigured, supabaseKey, supabaseUrl } from "@/lib/env";

let defaultLocale: { value: Locale; expires: number } | null = null;

/** The default language chosen in the dashboard, remembered for a minute per instance. */
async function getDefaultLocale(): Promise<Locale> {
  if (defaultLocale && defaultLocale.expires > Date.now()) return defaultLocale.value;
  let value: Locale = "en";
  try {
    const res = await fetch(`${supabaseUrl}/rest/v1/site_settings?select=default_locale`, {
      headers: { apikey: supabaseKey },
      signal: AbortSignal.timeout(2000),
    });
    const [row] = await res.json();
    if (isLocale(row?.default_locale)) value = row.default_locale;
  } catch {
    // Unreachable database: English is a safe default.
  }
  defaultLocale = { value, expires: Date.now() + 60_000 };
  return value;
}

/** Refreshes the session cookie and turns away signed-out visitors early.
 *  Real authorization happens in requireAdmin(), in each action and in the database. */
async function adminSession(request: NextRequest) {
  if (!isConfigured) return NextResponse.next();
  let response = NextResponse.next({ request });
  const supabase = createServerClient(supabaseUrl, supabaseKey, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(list) {
        for (const { name, value } of list) request.cookies.set(name, value);
        response = NextResponse.next({ request });
        for (const { name, value, options } of list) response.cookies.set(name, value, options);
      },
    },
  });
  const { data } = await supabase.auth.getClaims();
  if (!data?.claims && request.nextUrl.pathname !== "/admin/login") {
    return NextResponse.redirect(new URL("/admin/login", request.url));
  }
  return response;
}

export async function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  if (pathname === "/admin" || pathname.startsWith("/admin/")) return adminSession(request);
  if (isLocale(pathname.split("/")[1])) return NextResponse.next();

  const saved = request.cookies.get(LOCALE_COOKIE)?.value;
  const locale = isLocale(saved) ? saved : await getDefaultLocale();
  const url = request.nextUrl.clone();
  url.pathname = `/${locale}${pathname === "/" ? "" : pathname}`;
  return NextResponse.redirect(url);
}

export const config = {
  // Everything except Next internals, API routes and files with an extension.
  matcher: ["/((?!_next/|api/|.*\\.[a-zA-Z0-9]+$).*)"],
};
