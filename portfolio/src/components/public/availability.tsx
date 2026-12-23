import type { Dictionary } from "@/i18n";
import type { Availability } from "@/lib/validations/settings";
import { cn } from "@/lib/utils";

const dots = { available: "bg-emerald-400", limited: "bg-amber-400", unavailable: "bg-slate-400" };

export function AvailabilityStatus({ value, note, t, className }: {
  value: Availability; note?: string; t: Dictionary; className?: string;
}) {
  return (
    <p className={cn("flex items-center gap-2.5 text-sm font-medium", className)}>
      <span aria-hidden className={cn("size-2.5 shrink-0 rounded-full", dots[value])} />
      {note || t.availability[value]}
    </p>
  );
}
