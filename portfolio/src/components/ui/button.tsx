import { cva, type VariantProps } from "class-variance-authority";
import { Slot } from "radix-ui";
import { cn } from "@/lib/utils";

export const buttonVariants = cva(
  "inline-flex shrink-0 items-center justify-center gap-2 rounded-control font-medium whitespace-nowrap transition-colors duration-200 disabled:pointer-events-none disabled:opacity-55 [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4",
  {
    variants: {
      variant: {
        primary: "bg-brand text-white hover:bg-[color-mix(in_oklab,var(--secondary)_86%,black)]",
        navy: "bg-navy text-white hover:bg-[color-mix(in_oklab,var(--primary)_88%,white)]",
        light: "bg-white text-navy hover:bg-tint",
        outline: "border bg-surface text-ink hover:border-brand/50 hover:bg-tint",
        "outline-light": "border border-white/30 text-white hover:border-white/60 hover:bg-white/10",
        ghost: "text-ink hover:bg-ink/6",
        danger: "bg-danger text-white hover:bg-[color-mix(in_oklab,var(--color-danger)_88%,black)]",
        link: "text-brand underline-offset-4 hover:underline",
      },
      size: { sm: "h-9 px-3 text-sm", md: "h-11 px-4 text-sm", lg: "h-13 px-6 text-base", icon: "size-11", "icon-sm": "size-9" },
    },
    defaultVariants: { variant: "primary", size: "md" },
  },
);

export function Button({
  className, variant, size, asChild, type = "button", ...props
}: React.ComponentProps<"button"> & VariantProps<typeof buttonVariants> & { asChild?: boolean }) {
  const classes = cn(buttonVariants({ variant, size }), className);
  return asChild ? <Slot.Root className={classes} {...props} /> : <button type={type} className={classes} {...props} />;
}
