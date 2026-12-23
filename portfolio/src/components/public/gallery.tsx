"use client";
import { ChevronLeft, ChevronRight, X } from "lucide-react";
import Image from "next/image";
import { Dialog } from "radix-ui";
import { useState } from "react";
import type { Image as Picture } from "@/lib/content";
import { cn } from "@/lib/utils";

export function Gallery({ images, title, labels, rtl }: {
  images: (Picture & { alt: string })[];
  title: string;
  labels: { open: string[]; close: string; next: string; previous: string };
  rtl: boolean;
}) {
  const [index, setIndex] = useState<number | null>(null);
  const current = index === null ? null : images[index];
  const move = (step: number) => setIndex((i) => (i === null ? i : (i + step + images.length) % images.length));
  const control = "grid size-12 place-items-center rounded-full bg-white/12 text-white transition-colors hover:bg-white/25 focus-visible:outline-white";

  return (
    <Dialog.Root open={current !== null} onOpenChange={(open) => !open && setIndex(null)}>
      <ul className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-3">
        {images.map((image, i) => (
          // The first picture leads when it would otherwise leave a gap.
          <li key={image.url} className={cn(i === 0 && images.length % 2 === 1 && "col-span-2 lg:col-span-1")}>
            <button type="button" onClick={() => setIndex(i)} aria-label={labels.open[i]} className="group relative block aspect-[4/3] w-full overflow-hidden rounded-xl border bg-ink/6">
              <Image src={image.url} alt={image.alt} fill sizes="(min-width: 1024px) 380px, 50vw" className="object-cover transition-transform duration-500 group-hover:scale-[1.03]" />
            </button>
          </li>
        ))}
      </ul>
      <Dialog.Portal>
        <Dialog.Overlay className="fixed inset-0 z-50 bg-[#07111f]/94" />
        <Dialog.Content
          aria-describedby={undefined}
          className="fixed inset-0 z-50 flex flex-col p-4 focus:outline-none sm:p-8"
          onKeyDown={(e) => {
            if (e.key === "ArrowRight") move(rtl ? -1 : 1);
            if (e.key === "ArrowLeft") move(rtl ? 1 : -1);
          }}
        >
          <Dialog.Title className="sr-only">{title}</Dialog.Title>
          <Dialog.Close aria-label={labels.close} className={cn(control, "ms-auto")}><X /></Dialog.Close>
          {current && (
            <div className="relative my-4 flex-1">
              <Image key={current.url} src={current.url} alt={current.alt} fill sizes="100vw" className="object-contain" />
            </div>
          )}
          <div className="flex items-center justify-center gap-4 text-white">
            <button type="button" onClick={() => move(-1)} aria-label={labels.previous} className={control}><ChevronLeft className="rtl:rotate-180" /></button>
            <span className="min-w-14 text-center text-sm tabular-nums" dir="ltr" aria-live="polite">{(index ?? 0) + 1} / {images.length}</span>
            <button type="button" onClick={() => move(1)} aria-label={labels.next} className={control}><ChevronRight className="rtl:rotate-180" /></button>
          </div>
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
