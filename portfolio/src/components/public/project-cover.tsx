import Image from "next/image";
import type { Image as Picture } from "@/lib/content";
import { cn } from "@/lib/utils";

/** The cover image, or a drawn panel carrying the project's name until one is uploaded. */
export function ProjectCover({ cover, title, slug, sizes, priority, className }: {
  cover: (Picture & { alt: string }) | null; title: string; slug: string; sizes: string; priority?: boolean; className?: string;
}) {
  if (cover)
    return (
      <span className={cn("relative block overflow-hidden bg-ink/6", className)}>
        <Image src={cover.url} alt={cover.alt} fill sizes={sizes} priority={priority} className="object-cover" />
      </span>
    );
  // Same slug, same drawing: node heights come from its characters.
  const ys = Array.from({ length: 5 }, (_, i) => 60 + ((slug.charCodeAt(i % slug.length) * (i + 7)) % 160));
  const points = ys.map((y, i) => [40 + i * 140, y]);
  return (
    <span aria-hidden className={cn("relative block overflow-hidden bg-navy", className)}>
      <svg viewBox="0 0 640 400" preserveAspectRatio="xMidYMid slice" className="absolute inset-0 size-full rtl:-scale-x-100">
        <path
          d={points.map(([x, y], i) => (i ? `C${x - 70} ${points[i - 1][1]} ${x - 70} ${y} ${x} ${y}` : `M${x} ${y}`)).join(" ")}
          fill="none" stroke="var(--accent)" strokeOpacity="0.75" strokeWidth="2.5"
        />
        {points.map(([x, y], i) => <circle key={x} cx={x} cy={y} r={i === 4 ? 11 : 7} fill={i === 4 ? "var(--accent)" : "var(--primary)"} stroke="var(--accent)" strokeWidth="2.5" />)}
      </svg>
      <span className="absolute inset-x-0 bottom-0 p-[6%] text-[clamp(1.5rem,3vw,2.5rem)] leading-tight font-bold tracking-tight text-white">{title}</span>
    </span>
  );
}
