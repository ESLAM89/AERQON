"use client";
import { ar } from "@/i18n/ar";
import { en } from "@/i18n/en";

/** Last resort when a root layout fails, for example with the database unreachable and nothing cached. */
export default function GlobalError({ retry }: { error: unknown; retry: () => void }) {
  const rtl = typeof window !== "undefined" && window.location.pathname.startsWith("/ar");
  const t = (rtl ? ar : en).failure;
  return (
    <html lang={rtl ? "ar" : "en"} dir={rtl ? "rtl" : "ltr"}>
      <body style={{ fontFamily: "system-ui, sans-serif", display: "grid", placeItems: "center", minHeight: "100dvh", margin: 0, color: "#172033", background: "#F8FAFC", textAlign: "center" }}>
        <main style={{ padding: 24 }}>
          <h1>{t.title}</h1>
          <p>{t.text}</p>
          <button type="button" onClick={retry} style={{ font: "inherit", padding: "12px 20px", borderRadius: 10, border: 0, background: "#2563EB", color: "#fff", cursor: "pointer" }}>{t.retry}</button>
        </main>
      </body>
    </html>
  );
}
