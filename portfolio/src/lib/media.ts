/** Upload rules shared by the browser (early feedback) and the server (enforcement).
 *  SVG is left out on purpose: it can carry scripts. */
export const MB = 1024 * 1024;
export const mediaKinds = {
  image: {
    bucket: "media",
    maxBytes: 10 * MB,
    types: { "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp", "image/avif": "avif", "image/gif": "gif", "image/x-icon": "ico", "image/vnd.microsoft.icon": "ico" } as Record<string, string>,
  },
  document: { bucket: "documents", maxBytes: 20 * MB, types: { "application/pdf": "pdf" } as Record<string, string> },
} as const;
export type MediaKind = keyof typeof mediaKinds;
export const folders = ["general", "projects", "brand", "profile", "testimonials", "documents"] as const;
export type Folder = (typeof folders)[number];

export const kindOf = (mime: string): MediaKind | null =>
  mime in mediaKinds.image.types ? "image" : mime in mediaKinds.document.types ? "document" : null;

export function checkFile(file: { type: string; size: number }, allowed?: MediaKind): "fileType" | "fileSize" | null {
  const kind = kindOf(file.type);
  if (!kind || (allowed && kind !== allowed)) return "fileType";
  return file.size > 0 && file.size <= mediaKinds[kind].maxBytes ? null : "fileSize";
}

/** Recognises a file by its first bytes, whatever its name or declared type says. */
export function sniffExtension(bytes: Uint8Array): string | null {
  const ascii = (from: number, to: number) => String.fromCharCode(...bytes.slice(from, to));
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return "jpg";
  if (ascii(1, 4) === "PNG" && bytes[0] === 0x89) return "png";
  if (ascii(0, 4) === "RIFF" && ascii(8, 12) === "WEBP") return "webp";
  if (ascii(4, 8) === "ftyp" && /avi[fs]/.test(ascii(8, 32))) return "avif";
  if (ascii(0, 4) === "GIF8") return "gif";
  if (bytes[0] === 0 && bytes[1] === 0 && bytes[2] === 1 && bytes[3] === 0) return "ico";
  if (ascii(0, 5) === "%PDF-") return "pdf";
  return null;
}

export type MediaItem = {
  id: string; url: string; name: string; mime: string; size: number; folder: string;
  width: number | null; height: number | null; createdAt: string; inUse: boolean;
};
