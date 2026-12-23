import { NextResponse, type NextRequest } from "next/server";
import { isLocale, LOCALE_COOKIE } from "@/i18n/config";
import { START_PATH_HEADER } from "@/app/start/header";
import { SESSION_COOKIE } from "@/lib/auth/session-cookie";

export function proxy(request: NextRequest) {
  const { pathname } = request.nextUrl;
  if (pathname === "/admin" || pathname.startsWith("/admin/")) {
    // Turns signed-out visitors away early. Real authorization happens on the server,
    // in requireAdmin() and in each action: having a cookie proves nothing.
    if (request.cookies.has(SESSION_COOKIE) || pathname === "/admin/login") return NextResponse.next();
    return NextResponse.redirect(new URL("/admin/login", request.url));
  }
  if (isLocale(pathname.split("/")[1])) return NextResponse.next();

  const url = request.nextUrl.clone();
  const saved = request.cookies.get(LOCALE_COOKIE)?.value;
  if (isLocale(saved)) {
    url.pathname = `/${saved}${pathname === "/" ? "" : pathname}`;
    return NextResponse.redirect(url);
  }
  // First visit: the default language is a setting, which that route looks up.
  const headers = new Headers(request.headers);
  headers.set(START_PATH_HEADER, pathname + url.search);
  url.pathname = "/start";
  return NextResponse.rewrite(url, { request: { headers } });
}

export const config = {
  // Everything except Next internals, API routes and files with an extension.
  matcher: ["/((?!_next/|api/|.*\\.[a-zA-Z0-9]+$).*)"],
};
