"use client";
import { X } from "lucide-react";
import { Dialog as D } from "radix-ui";
import { cn } from "@/lib/utils";

export const Dialog = D.Root;
export const DialogTrigger = D.Trigger;
export const DialogClose = D.Close;

const overlay = "fixed inset-0 z-50 bg-navy/55 data-[state=open]:animate-in";

/** `panel` slides from the side and fills phones; `center` is a regular dialog. */
export function DialogContent({
  className, children, title, description, closeLabel, layout = "center", ...props
}: React.ComponentProps<typeof D.Content> & {
  title: string; description?: string; closeLabel: string; layout?: "center" | "panel";
}) {
  return (
    <D.Portal>
      <D.Overlay className={overlay} />
      <D.Content
        aria-describedby={description ? undefined : ""}
        className={cn(
          "fixed z-50 flex flex-col bg-surface shadow-2xl focus:outline-none",
          layout === "center"
            ? "inset-x-0 bottom-0 max-h-[92dvh] rounded-t-card sm:inset-auto sm:top-1/2 sm:left-1/2 sm:w-[calc(100%-2rem)] sm:max-w-lg sm:-translate-x-1/2 sm:-translate-y-1/2 sm:rounded-card"
            : "inset-y-0 inset-e-0 w-full sm:max-w-2xl",
          className,
        )}
        {...props}
      >
        <div className="flex items-start justify-between gap-4 border-b px-5 py-4">
          <div>
            <D.Title className="type-heading">{title}</D.Title>
            {description && <D.Description className="mt-1 text-sm text-muted">{description}</D.Description>}
          </div>
          <D.Close aria-label={closeLabel} className="-m-2 rounded-control p-2.5 text-muted hover:bg-ink/6 hover:text-ink">
            <X className="size-5" />
          </D.Close>
        </div>
        {children}
      </D.Content>
    </D.Portal>
  );
}
