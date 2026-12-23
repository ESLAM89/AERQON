"use client";
import { MailOpen, Trash2 } from "lucide-react";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { Button } from "@/components/ui/button";
import { Label, Select, Textarea } from "@/components/ui/input";
import { useAction, useAdminI18n } from "@/hooks/use-admin";
import { inquiryStatuses, type InquiryStatus } from "@/lib/validations/inquiry";
import { addNote, deleteInquiry, deleteNote, updateInquiry } from "@/services/admin/inquiries";
import { ConfirmDialog, LocalTime } from "./bits";

/** Opening an inquiry marks it as read, once. */
export function MarkRead({ id }: { id: string }) {
  const done = useRef(false);
  useEffect(() => {
    if (done.current) return;
    done.current = true;
    void updateInquiry(id, { is_read: true });
  }, [id]);
  return null;
}

export function InquiryControls({ id, status }: { id: string; status: InquiryStatus }) {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  const router = useRouter();
  const [confirm, setConfirm] = useState(false);
  return (
    <section className="rounded-card border bg-surface p-5">
      <Label htmlFor="status" className="mb-2">{t("status")}</Label>
      <Select id="status" value={status} disabled={pending} onChange={(e) => void run(() => updateInquiry(id, { status: e.target.value }), t("statusUpdated"))}>
        {inquiryStatuses.map((s) => <option key={s} value={s}>{t(s)}</option>)}
      </Select>
      <div className="mt-4 flex flex-wrap gap-2">
        <Button variant="outline" size="sm" disabled={pending} onClick={async () => { if ((await run(() => updateInquiry(id, { is_read: false }), t("markedUnread"))).ok) router.push("/admin/inquiries"); }}><MailOpen />{t("markUnread")}</Button>
        <Button variant="ghost" size="sm" className="text-danger" onClick={() => setConfirm(true)}><Trash2 />{t("delete")}</Button>
      </div>
      <ConfirmDialog open={confirm} onOpenChange={setConfirm} pending={pending} title={t("deleteInquiry")} text={t("deleteInquiryText")} confirmLabel={t("delete")}
        onConfirm={async () => { if ((await run(() => deleteInquiry(id), t("deleted"))).ok) router.replace("/admin/inquiries"); }} />
    </section>
  );
}

export function InquiryNotes({ inquiryId, notes }: { inquiryId: string; notes: { id: string; body: string; created_at: string }[] }) {
  const { t } = useAdminI18n();
  const { run, pending } = useAction();
  const [body, setBody] = useState("");
  const [target, setTarget] = useState<string | null>(null);
  return (
    <section className="rounded-card border bg-surface p-5">
      <Label htmlFor="note" className="text-base font-semibold">{t("notes")}</Label>
      <p className="mt-1 text-sm text-muted">{t("notesHint")}</p>
      <Textarea id="note" rows={3} maxLength={4000} className="mt-3" value={body} onChange={(e) => setBody(e.target.value)} />
      <Button size="sm" className="mt-3" disabled={pending || !body.trim()} onClick={async () => { if ((await run(() => addNote(inquiryId, body), t("noteAdded"))).ok) setBody(""); }}>{t("addNote")}</Button>
      {notes.length > 0 && (
        <ul className="mt-5 divide-y border-t">
          {notes.map((n) => (
            <li key={n.id} className="flex items-start gap-3 py-3">
              <div className="min-w-0 flex-1"><p dir="auto" className="break-words whitespace-pre-wrap">{n.body}</p><p className="mt-1 text-xs text-muted"><LocalTime value={n.created_at} withTime /></p></div>
              <Button variant="ghost" size="icon-sm" aria-label={t("deleteNote")} className="text-danger" disabled={pending} onClick={() => setTarget(n.id)}><Trash2 /></Button>
            </li>
          ))}
        </ul>
      )}
      <ConfirmDialog open={target !== null} onOpenChange={(open) => { if (!open) setTarget(null); }} pending={pending} title={t("deleteNote")} text={t("deleteNoteText")} confirmLabel={t("delete")}
        onConfirm={async () => { if (target && (await run(() => deleteNote(inquiryId, target), t("deleted"))).ok) setTarget(null); }} />
    </section>
  );
}
