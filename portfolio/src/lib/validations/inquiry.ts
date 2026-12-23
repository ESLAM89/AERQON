import { z } from "zod";
import { requiredText, text } from "./shared";

export const projectTypes = ["mobile_app", "business_system", "erp", "api_integration", "firebase", "maintenance", "custom", "other"] as const;
export const budgets = ["unsure", "under_3k", "3k_10k", "10k_25k", "over_25k"] as const;

export const inquirySchema = z.object({
  name: requiredText(120).min(2, "tooShort"),
  company: text(160),
  email: z.string().trim().min(1, "required").max(254, "tooLong").pipe(z.email("email")),
  phone: text(30).refine((v) => v === "" || /^\+?[0-9 ()-]{7,}$/.test(v), "phone"),
  country: z.string().regex(/^[A-Z]{2}$/, "required"),
  project_type: z.enum(projectTypes, "required"),
  budget: z.enum(budgets, "required"),
  message: requiredText(5000).min(20, "messageShort"),
});
export type InquiryInput = z.input<typeof inquirySchema>;

export const inquiryStatuses = ["new", "contacted", "meeting_scheduled", "proposal_sent", "negotiation", "won", "lost"] as const;
export type InquiryStatus = (typeof inquiryStatuses)[number];
