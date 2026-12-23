import { z } from "zod";

// Messages are dictionary keys (`errors.*`), translated where they are shown.
export const uuid = z.uuid("invalid");
export const text = (max: number) => z.string().trim().max(max, "tooLong");
export const requiredText = (max: number) => text(max).min(1, "required");
export const slug = z
  .string()
  .trim()
  .min(1, "required")
  .max(80, "tooLong")
  .regex(/^[a-z0-9]+(-[a-z0-9]+)*$/, "slug");
export const optionalUrl = z
  .string()
  .trim()
  .max(500, "tooLong")
  .refine((v) => v === "" || isUrl(v, ["https:", "http:"]), "url");
export const lines = (max = 40) =>
  z.array(z.string()).transform((v) => v.map((s) => s.trim()).filter(Boolean)).pipe(z.array(z.string().max(300, "tooLong")).max(max, "tooMany"));

export function isUrl(value: string, protocols: string[]) {
  try {
    const url = new URL(value);
    return protocols.includes(url.protocol) && url.hostname.includes(".");
  } catch {
    return false;
  }
}

/** A chosen file. Only `id` is stored; the rest lets the form show a preview. */
export const mediaRef = z.object({ id: uuid, url: z.string(), name: z.string(), mime: z.string() });
export type MediaRef = z.infer<typeof mediaRef>;

export const both = <T extends z.ZodType>(schema: T) => z.object({ en: schema, ar: schema });
