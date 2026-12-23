import "server-only";
import { en } from "@/i18n/en";
import { countryName } from "@/lib/countries";
import { siteUrl } from "@/lib/env";
import type { inquirySchema } from "@/lib/validations/inquiry";
import type { z } from "zod";

type Inquiry = z.output<typeof inquirySchema>;

/** Tells the owner about a new inquiry by e-mail and/or webhook, when configured.
 *  The inquiry is already saved, so a failure here is logged and nothing is lost. */
export async function notifyOwner(id: string, inquiry: Inquiry) {
  const link = `${siteUrl}/admin/inquiries/${id}`;
  const details = {
    name: inquiry.name,
    company: inquiry.company,
    email: inquiry.email,
    phone: inquiry.phone,
    country: countryName(inquiry.country, "en"),
    projectType: en.contact.types[inquiry.project_type],
    budget: en.contact.budgets[inquiry.budget],
    message: inquiry.message,
  };
  const { RESEND_API_KEY, INQUIRY_EMAIL_FROM, INQUIRY_EMAIL_TO, INQUIRY_WEBHOOK_URL } = process.env;
  const post = async (channel: string, url: string, body: unknown, headers: Record<string, string> = {}) => {
    try {
      const res = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json", ...headers },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(10_000),
      });
      if (!res.ok) console.error(`Inquiry ${channel} notification refused: HTTP ${res.status}`);
    } catch (error) {
      console.error(`Inquiry ${channel} notification failed`, error);
    }
  };

  const jobs: Promise<void>[] = [];
  if (INQUIRY_WEBHOOK_URL)
    jobs.push(post("webhook", INQUIRY_WEBHOOK_URL, { text: `New inquiry from ${inquiry.name}: ${link}`, id, link, ...details }));
  if (RESEND_API_KEY && INQUIRY_EMAIL_FROM && INQUIRY_EMAIL_TO) {
    const text = Object.entries(details).filter(([, v]) => v).map(([k, v]) => `${k}: ${v}`).join("\n");
    jobs.push(
      post(
        "e-mail",
        "https://api.resend.com/emails",
        { from: INQUIRY_EMAIL_FROM, to: [INQUIRY_EMAIL_TO], reply_to: inquiry.email, subject: `New inquiry from ${inquiry.name.replace(/[\r\n]+/g, " ")}`, text: `${text}\n\n${link}` },
        { Authorization: `Bearer ${RESEND_API_KEY}` },
      ),
    );
  }
  await Promise.all(jobs);
}
