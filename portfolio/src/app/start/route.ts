import { NextResponse } from "next/server";
import { getSettings } from "@/lib/content";
import { START_PATH_HEADER } from "./header";

/** Sends a first-time visitor to the default language. Reached through proxy.ts, not by its own address. */
export async function GET(request: Request) {
  // Always a path on this site: the language in front keeps "//other.site" from being a host.
  const path = request.headers.get(START_PATH_HEADER) ?? "/";
  const locale = await getSettings().then((s) => s.defaultLocale, () => "en");
  const headers = { Location: `/${locale}${path === "/" ? "" : path.replace(/^\/?/, "/")}`, "Cache-Control": "no-store" };
  return new NextResponse(null, { status: 307, headers });
}
