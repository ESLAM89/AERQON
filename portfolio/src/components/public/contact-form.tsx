"use client";
import { zodResolver } from "@hookform/resolvers/zod";
import { CircleCheck, Send } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import { useForm, type FieldPath } from "react-hook-form";
import type { z } from "zod";
import { Button } from "@/components/ui/button";
import { Input, Label, Select, Textarea } from "@/components/ui/input";
import type { Dictionary } from "@/i18n";
import type { Locale } from "@/i18n/config";
import { budgets, inquirySchema, projectTypes, type InquiryInput } from "@/lib/validations/inquiry";
import { cn } from "@/lib/utils";
import { submitInquiry } from "@/services/inquiries";

type Labels = Dictionary["contact"] & { errors: Dictionary["errors"] };
type Countries = Record<"first" | "rest", { code: string; name: string }[]>;

type InquiryOutput = z.output<typeof inquirySchema>;

const empty = { name: "", company: "", email: "", phone: "", country: "", project_type: "", budget: "", message: "" } as unknown as InquiryInput;

export function ContactForm({ locale, t, countries }: { locale: Locale; t: Labels; countries: Countries }) {
  const form = useForm({ resolver: zodResolver(inquirySchema), defaultValues: empty });
  const { errors, isSubmitting } = form.formState;
  const [failure, setFailure] = useState<string | null>(null);
  const [sent, setSent] = useState(false);
  const openedAt = useRef(0);
  const trap = useRef<HTMLInputElement>(null);
  const done = useRef<HTMLHeadingElement>(null);
  const { setValue } = form;

  useEffect(() => {
    openedAt.current = Date.now();
    // Arriving from a service page starts the message with that service.
    const service = new URLSearchParams(window.location.search).get("service");
    if (service) setValue("message", `${service.slice(0, 120)}\n\n`);
  }, [setValue]);
  useEffect(() => {
    if (sent) done.current?.focus();
  }, [sent]);

  async function send(values: InquiryOutput) {
    setFailure(null);
    const result = await submitInquiry(values, { locale, trap: trap.current?.value ?? "", elapsed: Date.now() - openedAt.current })
      .catch(() => ({ ok: false, error: "server" }) as const);
    if (result.ok) {
      form.reset(empty);
      setSent(true);
    } else setFailure(t.errors[result.error]);
  }

  if (sent)
    return (
      <div className="self-start rounded-card border bg-surface px-6 py-14 text-center">
        <CircleCheck aria-hidden className="mx-auto size-11 text-success" />
        <h2 ref={done} tabIndex={-1} className="type-title mt-5 focus:outline-none">{t.sentTitle}</h2>
        <p className="mx-auto mt-3 max-w-md leading-relaxed text-muted">{t.sentText}</p>
        <Button variant="outline" className="mt-7" onClick={() => { openedAt.current = Date.now(); setSent(false); }}>{t.another}</Button>
      </div>
    );

  // Label, control and error for one field, wired together for assistive technology.
  const field = (name: FieldPath<InquiryInput>, label: string, render: (props: object) => React.ReactNode, opts: { optional?: boolean; hint?: string; wide?: boolean } = {}) => {
    const key = errors[name]?.message as keyof Dictionary["errors"] | undefined;
    const described = [opts.hint && `${name}-hint`, key && `${name}-error`].filter(Boolean).join(" ") || undefined;
    return (
      <div className={cn(opts.wide && "sm:col-span-2")}>
        <Label htmlFor={name}>{label}{opts.optional && <span className="font-normal text-muted"> ({t.optional})</span>}</Label>
        {opts.hint && <p id={`${name}-hint`} className="mt-1 text-sm text-muted">{opts.hint}</p>}
        <div className="mt-2">{render({ id: name, "aria-invalid": Boolean(key), "aria-describedby": described, "aria-required": !opts.optional, ...form.register(name) })}</div>
        {key && <p id={`${name}-error`} className="mt-1.5 text-sm text-danger">{t.errors[key] ?? t.errors.invalid}</p>}
      </div>
    );
  };

  return (
    <form onSubmit={(e) => form.handleSubmit(send)(e)} noValidate className="grid gap-x-5 gap-y-6 self-start sm:grid-cols-2">
      {field("name", t.name, (p) => <Input autoComplete="name" {...p} />)}
      {field("company", t.company, (p) => <Input autoComplete="organization" {...p} />, { optional: true })}
      {field("email", t.email, (p) => <Input type="email" dir="ltr" autoComplete="email" className="rtl:text-right" {...p} />)}
      {field("phone", t.phone, (p) => <Input type="tel" dir="ltr" autoComplete="tel" className="rtl:text-right" {...p} />, { optional: true })}
      {field("country", t.country, (p) => (
        <Select autoComplete="country" {...p}>
          <option value="" disabled>{t.choose}</option>
          {countries.first.map((c) => <option key={c.code} value={c.code}>{c.name}</option>)}
          <hr />
          {countries.rest.map((c) => <option key={c.code} value={c.code}>{c.name}</option>)}
        </Select>
      ))}
      {field("project_type", t.projectType, (p) => (
        <Select {...p}>
          <option value="" disabled>{t.choose}</option>
          {projectTypes.map((v) => <option key={v} value={v}>{t.types[v]}</option>)}
        </Select>
      ))}
      {field("budget", t.budget, (p) => (
        <Select {...p}>
          <option value="" disabled>{t.choose}</option>
          {budgets.map((v) => <option key={v} value={v}>{t.budgets[v]}</option>)}
        </Select>
      ), { wide: true })}
      {field("message", t.message, (p) => <Textarea rows={7} {...p} />, { hint: t.messageHint, wide: true })}
      <div aria-hidden className="absolute -z-10 h-0 w-0 overflow-hidden opacity-0">
        <label>{t.trap}<input ref={trap} type="text" name="website" tabIndex={-1} autoComplete="off" /></label>
      </div>
      <div className="sm:col-span-2">
        {failure && <p role="alert" className="mb-4 rounded-control bg-danger/8 px-4 py-3 text-sm text-danger">{failure}</p>}
        <Button type="submit" size="lg" disabled={isSubmitting} className="w-full sm:w-auto">
          <Send className="rtl:-scale-x-100" />{isSubmitting ? t.sending : t.send}
        </Button>
      </div>
    </form>
  );
}
