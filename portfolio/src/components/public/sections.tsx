import Image from "next/image";
import Link from "next/link";
import { BrandIcon } from "@/components/shared/brand-icons";
import { Icon } from "@/components/shared/icon";
import { buttonVariants } from "@/components/ui/button";
import type { Dictionary } from "@/i18n";
import type { Locale } from "@/i18n/config";
import type { Skill } from "@/lib/content";
import { cn } from "@/lib/utils";

export function PageHeader({ title, text, children }: { title: string; text?: string; children?: React.ReactNode }) {
  return (
    <div className="shell pt-14 pb-10 sm:pt-20 sm:pb-14">
      <h1 className="type-hero max-w-4xl text-navy">{title}</h1>
      {text && <p className="type-lead mt-5 max-w-2xl text-muted">{text}</p>}
      {children}
    </div>
  );
}

export function ContactCta({ locale, t, whatsapp, title, text }: {
  locale: Locale; t: Dictionary; whatsapp: string; title: string; text: string;
}) {
  return (
    <section className="shell pb-[clamp(4rem,8vw,7rem)]">
      <div className="flex flex-col gap-8 rounded-[1.75rem] bg-navy px-6 py-12 text-white sm:px-12 lg:flex-row lg:items-center lg:justify-between lg:py-16 [&_:focus-visible]:outline-sky">
        <div className="max-w-xl">
          <h2 className="type-title">{title}</h2>
          <p className="type-lead mt-4 text-white/75">{text}</p>
        </div>
        <div className="flex flex-col gap-3 sm:flex-row lg:flex-col">
          <Link href={`/${locale}/contact`} className={buttonVariants({ variant: "light", size: "lg" })}>{t.cta.discuss}</Link>
          {whatsapp && (
            <a href={`https://wa.me/${whatsapp}`} target="_blank" rel="noopener noreferrer" className={buttonVariants({ variant: "outline-light", size: "lg" })}>
              <BrandIcon name="whatsapp" className="size-5" />{t.cta.whatsapp}
            </a>
          )}
        </div>
      </div>
    </section>
  );
}

/** The working process: a real sequence, so it is numbered and drawn along one line. */
export function ProcessLine({ steps }: { steps: { title: string; text: string }[] }) {
  return (
    <ol>
      {steps.map((step, i) => (
        <li key={i} className="group relative grid grid-cols-[2.75rem_1fr] gap-x-5 pb-9 last:pb-0">
          <span aria-hidden className="absolute inset-s-[1.3125rem] top-11 bottom-0 w-0.5 bg-sky/60 group-last:hidden" />
          <span className="grid size-11 place-items-center rounded-full border-2 border-sky bg-surface text-sm font-semibold text-navy tabular-nums">{i + 1}</span>
          <div className="pt-2">
            {step.title && <h3 className="type-heading">{step.title}</h3>}
            {step.text && <p className={cn("max-w-prose leading-relaxed text-muted", step.title && "mt-1.5")}>{step.text}</p>}
          </div>
        </li>
      ))}
    </ol>
  );
}

const categoryOrder = ["mobile", "backend", "apis", "tools", "design"] as const;
export const groupSkills = (skills: Skill[]) =>
  categoryOrder.map((category) => ({ category, items: skills.filter((s) => s.category === category) })).filter((g) => g.items.length);

export function SkillMark({ skill, className }: { skill: Skill; className?: string }) {
  return skill.logo ? (
    <Image src={skill.logo.url} alt="" width={40} height={40} className={cn("size-5 object-contain", className)} />
  ) : (
    <Icon name={skill.icon} className={cn("size-5 text-brand", className)} />
  );
}
