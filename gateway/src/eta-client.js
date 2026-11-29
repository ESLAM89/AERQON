// Egyptian Tax Authority e-invoicing REST API: OAuth2 client credentials, submission, details, cancellation.

export class EtaError extends Error {
  constructor(message, status, body) {
    super(message);
    this.status = status;
    this.body = body;
  }
}

/** Flattens ETA error objects ({code, message, details:[{message, target}]}) into readable lines. */
export function etaErrorText(err) {
  if (!err) return '';
  if (typeof err === 'string') return err;
  const lines = [];
  if (err.message) lines.push(err.message);
  for (const d of err.details || []) lines.push(`${d.target ? `${d.target}: ` : ''}${d.message || d.code || ''}`);
  if (err.error_description) lines.push(err.error_description);
  if (err.error && typeof err.error === 'object') lines.push(etaErrorText(err.error));
  else if (err.error && !lines.length) lines.push(String(err.error));
  return lines.filter(Boolean).join('\n');
}

/** Short Arabic summary of failed validation steps from GET documents/{uuid}/details. */
export function validationErrors(details) {
  const steps = details?.validationResults?.validationSteps || [];
  return steps
    .filter((s) => String(s.status).toLowerCase() === 'invalid')
    .map((s) => `${s.name}: ${etaErrorText(s.error) || 'غير صالح'}`)
    .join('\n');
}

export class EtaClient {
  constructor({ idUrl, apiUrl, clientId, clientSecret }, fetchImpl = fetch) {
    Object.assign(this, { idUrl, apiUrl, clientId, clientSecret });
    this.fetch = fetchImpl;
    this.token = null;
    this.expires = 0;
  }

  async accessToken(force = false) {
    if (!force && this.token && Date.now() < this.expires - 60_000) return this.token;
    const res = await this.fetch(`${this.idUrl}/connect/token`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'client_credentials', client_id: this.clientId, client_secret: this.clientSecret, scope: 'InvoicingAPI' }),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok || !body.access_token) {
      throw new EtaError(`فشل تسجيل الدخول إلى منظومة الفاتورة الإلكترونية: ${etaErrorText(body) || res.status}`, 502, body);
    }
    this.token = body.access_token;
    this.expires = Date.now() + (Number(body.expires_in) || 3600) * 1000;
    return this.token;
  }

  async call(method, path, json, retry = true) {
    const res = await this.fetch(`${this.apiUrl}${path}`, {
      method,
      headers: { Authorization: `Bearer ${await this.accessToken()}`, 'Content-Type': 'application/json', Accept: 'application/json' },
      body: json === undefined ? undefined : JSON.stringify(json),
    });
    if (res.status === 401 && retry) {
      this.token = null;
      return this.call(method, path, json, false);
    }
    const text = await res.text();
    let body = {};
    try {
      body = text ? JSON.parse(text) : {};
    } catch {
      body = { message: text };
    }
    if (!res.ok) throw new EtaError(etaErrorText(body) || `ETA HTTP ${res.status}`, res.status, body);
    return body;
  }

  /** Submits signed documents. Returns { submissionId, acceptedDocuments[], rejectedDocuments[] }. */
  submit(documents) {
    return this.call('POST', '/api/v1/documentsubmissions', { documents });
  }

  details(uuid) {
    return this.call('GET', `/api/v1/documents/${encodeURIComponent(uuid)}/details`);
  }

  /** Issuer cancellation (allowed by ETA within its cancellation window after the document is valid). */
  cancel(uuid, reason) {
    return this.call('PUT', `/api/v1/documents/state/${encodeURIComponent(uuid)}/state`, { status: 'cancelled', reason });
  }
}
