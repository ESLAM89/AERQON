// Small local journal of submissions: makes a retry of the same invoice idempotent and keeps an audit trail.
import { appendFileSync, existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

export class SubmissionStore {
  constructor(dir) {
    this.dir = dir;
    mkdirSync(dir, { recursive: true });
    this.file = join(dir, 'submissions.json');
    this.log = join(dir, 'audit.log');
    this.data = existsSync(this.file) ? JSON.parse(readFileSync(this.file, 'utf8')) : {};
  }

  key(tenantId, invoiceId) {
    return `${tenantId}/${invoiceId}`;
  }

  get(tenantId, invoiceId) {
    return this.data[this.key(tenantId, invoiceId)];
  }

  put(tenantId, invoiceId, entry) {
    this.data[this.key(tenantId, invoiceId)] = { ...entry, at: new Date().toISOString() };
    const tmp = `${this.file}.tmp`;
    writeFileSync(tmp, JSON.stringify(this.data, null, 1));
    renameSync(tmp, this.file);
  }

  audit(event) {
    appendFileSync(this.log, `${JSON.stringify({ at: new Date().toISOString(), ...event })}\n`);
  }
}
