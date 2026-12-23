"use client";
import { Switch as S } from "radix-ui";
import { cn } from "@/lib/utils";

export function Switch({ className, ...props }: React.ComponentProps<typeof S.Root>) {
  return (
    <S.Root
      className={cn(
        "relative h-7 w-12 shrink-0 rounded-full bg-muted/45 transition-colors data-[state=checked]:bg-brand disabled:opacity-55",
        className,
      )}
      {...props}
    >
      <S.Thumb className="absolute top-1 block size-5 rounded-full bg-white shadow transition-[inset-inline-start] duration-200 data-[state=checked]:inset-s-6 data-[state=unchecked]:inset-s-1" />
    </S.Root>
  );
}
