import type { NextConfig } from "next";

// Where uploaded images come from: the emulator on this machine, or this project's own bucket.
const emulator = !process.env.VERCEL && process.env.FIREBASE_STORAGE_EMULATOR_HOST ? new URL(`http://${process.env.FIREBASE_STORAGE_EMULATOR_HOST}`) : null;
const bucket = process.env.FIREBASE_STORAGE_BUCKET || (emulator && "demo-portfolio.firebasestorage.app");

const nextConfig: NextConfig = {
  poweredByHeader: false,
  turbopack: {
    root: __dirname,
    rules: { "*.css": { loaders: ["@tailwindcss/turbopack"], as: "*.css" } },
  },
  images: {
    formats: ["image/avif", "image/webp"],
    remotePatterns: bucket
      ? [
          {
            protocol: emulator ? "http" : "https",
            hostname: emulator?.hostname ?? "firebasestorage.googleapis.com",
            port: emulator?.port ?? "",
            pathname: `/v0/b/${bucket}/o/**`,
          },
        ]
      : [],
    // Only for the emulator on this machine; never enabled for a hosted project.
    dangerouslyAllowLocalIP: Boolean(emulator),
  },
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          { key: "Permissions-Policy", value: "camera=(), microphone=(), geolocation=()" },
          {
            key: "Content-Security-Policy",
            value: "frame-ancestors 'none'; object-src 'none'; base-uri 'self'; form-action 'self'",
          },
        ],
      },
      { source: "/admin/:path*", headers: [{ key: "X-Robots-Tag", value: "noindex, nofollow" }] },
    ];
  },
};

export default nextConfig;
