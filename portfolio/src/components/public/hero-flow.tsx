"use client";
import { motion, useReducedMotion } from "framer-motion";
import { BadgeCheck, Check, FileText, Inbox, Truck } from "lucide-react";
import Image from "next/image";
import type { Dictionary } from "@/i18n";
import { cn } from "@/lib/utils";

const stepIcons = [Inbox, FileText, BadgeCheck, Truck];
const PATH = "M44 40 V430 C44 505 130 505 300 478";

/**
 * The signature of the site: a request travels through a company's process and
 * arrives as a clear answer on a phone. Mirrors itself for Arabic.
 */
export function HeroFlow({ t, portrait, initials, rtl }: {
  t: Dictionary["hero"]; portrait: string | null; initials: string; rtl: boolean;
}) {
  const still = useReducedMotion();
  const enter = (delay: number, x = 0, y = 14) =>
    still ? {} : { initial: { opacity: 0, x: rtl ? -x : x, y }, animate: { opacity: 1, x: 0, y: 0 }, transition: { duration: 0.55, delay, ease: [0.22, 1, 0.36, 1] as const } };

  return (
    <div role="img" aria-label={t.flow} className="relative mx-auto aspect-[52/56] w-full max-w-[32.5rem] select-none">
      <motion.div {...enter(0.1)} className="absolute inset-e-0 top-0 h-[66%] w-[58%] overflow-hidden rounded-[1.75rem] bg-[color-mix(in_oklab,var(--primary)_82%,white)]">
        {portrait ? (
          <Image src={portrait} alt={t.portrait} fill priority sizes="(min-width: 1024px) 300px, 55vw" className="object-cover" />
        ) : (
          <span dir="ltr" className="absolute inset-0 grid place-items-center text-[clamp(3.5rem,11vw,6.5rem)] font-semibold tracking-tighter text-white/25">
            {initials}
          </span>
        )}
      </motion.div>

      <svg aria-hidden viewBox="0 0 520 560" className={cn("absolute inset-0 size-full", rtl && "-scale-x-100")}>
        <motion.path
          d={PATH}
          fill="none"
          stroke="var(--accent)"
          strokeWidth="2.5"
          strokeLinecap="round"
          initial={still ? false : { pathLength: 0 }}
          animate={{ pathLength: 1 }}
          transition={{ duration: 1.6, delay: 0.3, ease: "easeInOut" }}
        />
        {!still && (
          <circle r="6" fill="white" stroke="var(--accent)" strokeWidth="3">
            <animateMotion dur="7s" begin="1.9s" repeatCount="indefinite" path={PATH} calcMode="spline" keyPoints="0;1;1" keyTimes="0;0.75;1" keySplines="0.45 0 0.55 1;0 0 1 1" />
            <animate attributeName="opacity" dur="7s" begin="1.9s" repeatCount="indefinite" values="0;1;1;0;0" keyTimes="0;0.05;0.7;0.75;1" />
          </circle>
        )}
      </svg>

      <ol aria-hidden>
        {t.steps.map((label, i) => {
          const StepIcon = stepIcons[i];
          return (
            <motion.li
              key={label}
              {...enter(0.35 + i * 0.22, -16, 0)}
              className="absolute inset-s-0 flex h-[11.4%] w-[37%] items-center gap-[7%] rounded-xl bg-white px-[3%] text-ink shadow-[0_14px_30px_-14px_rgb(0_0_0/0.55)]"
              style={{ top: `${4 + i * 19.6}%` }}
            >
              <span className="grid aspect-square h-[62%] shrink-0 place-items-center rounded-lg bg-tint text-brand">
                <StepIcon className="size-[52%]" />
              </span>
              <span className="truncate text-[clamp(0.75rem,3.1vw,0.9375rem)] font-semibold">{label}</span>
            </motion.li>
          );
        })}
      </ol>

      <motion.div
        aria-hidden
        {...enter(1.25, 0, 24)}
        className="absolute inset-e-[7%] bottom-0 flex h-[53%] w-[43%] flex-col rounded-[1.6rem] border-[5px] border-[#0a1829] bg-canvas p-[4%] pt-[5%] text-ink shadow-[0_30px_50px_-20px_rgb(0_0_0/0.65)]"
      >
        <span className="mx-auto h-1.5 w-1/4 rounded-full bg-ink/15" />
        <span className="mt-[9%] text-[clamp(0.8125rem,3.4vw,1.0625rem)] font-bold">{t.screenTitle}</span>
        <span className="mt-[6%] flex h-[27%] items-end gap-[5%] rounded-lg bg-navy p-[6%]">
          {[38, 62, 48, 80, 66, 100].map((h, i) => (
            <motion.span
              key={i}
              className="flex-1 origin-bottom rounded-t-[3px] bg-sky"
              style={{ height: `${h}%` }}
              initial={still ? false : { scaleY: 0 }}
              animate={{ scaleY: 1 }}
              transition={{ duration: 0.5, delay: 1.6 + i * 0.07 }}
            />
          ))}
        </span>
        <span className="mt-[6%] flex flex-1 flex-col justify-evenly">
          {t.screenRows.map((row, i) => (
            <motion.span key={row} {...enter(1.9 + i * 0.18, 0, 6)} className="flex items-center gap-1.5 text-[clamp(0.625rem,2.5vw,0.8125rem)] font-medium">
              <span className="grid size-4 shrink-0 place-items-center rounded-full bg-brand text-white"><Check className="size-2.5" strokeWidth={3.5} /></span>
              <span className="truncate">{row}</span>
            </motion.span>
          ))}
        </span>
      </motion.div>
    </div>
  );
}
