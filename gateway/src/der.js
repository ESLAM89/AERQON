// Minimal DER (ASN.1) encoder / parser: just what CMS SignedData and X.509 field extraction need.

function lengthBytes(n) {
  if (n < 0x80) return Buffer.from([n]);
  const b = [];
  while (n > 0) {
    b.unshift(n & 0xff);
    n = Math.floor(n / 256);
  }
  return Buffer.from([0x80 | b.length, ...b]);
}

export function tlv(tag, ...parts) {
  const body = Buffer.concat(parts.map((p) => (Buffer.isBuffer(p) ? p : Buffer.from(p))));
  return Buffer.concat([Buffer.from([tag]), lengthBytes(body.length), body]);
}

export const seq = (...p) => tlv(0x30, ...p);
export const set = (...p) => tlv(0x31, ...p);
/// SET OF: DER requires the encoded elements in ascending byte order.
export const setOf = (items) => tlv(0x31, ...[...items].sort(Buffer.compare));
export const octet = (b) => tlv(0x04, b);
export const NULL = Buffer.from([0x05, 0x00]);
/// [n] context-specific constructed (EXPLICIT, or IMPLICIT for a constructed type).
export const ctx = (n, ...p) => tlv(0xa0 | n, ...p);

export function int(n) {
  if (Buffer.isBuffer(n)) return tlv(0x02, n);
  const b = [];
  do {
    b.unshift(n & 0xff);
    n = Math.floor(n / 256);
  } while (n > 0);
  if (b[0] & 0x80) b.unshift(0);
  return tlv(0x02, Buffer.from(b));
}

export function oid(s) {
  const a = s.split('.').map(Number);
  const out = [40 * a[0] + a[1]];
  for (const v of a.slice(2)) {
    const bytes = [v & 0x7f];
    let x = Math.floor(v / 128);
    while (x > 0) {
      bytes.unshift(0x80 | (x & 0x7f));
      x = Math.floor(x / 128);
    }
    out.push(...bytes);
  }
  return tlv(0x06, Buffer.from(out));
}

export function utcTime(d) {
  const p = (v) => String(v).padStart(2, '0');
  const s = `${p(d.getUTCFullYear() % 100)}${p(d.getUTCMonth() + 1)}${p(d.getUTCDate())}${p(d.getUTCHours())}${p(d.getUTCMinutes())}${p(d.getUTCSeconds())}Z`;
  return tlv(0x17, Buffer.from(s, 'ascii'));
}

/// Reads one TLV at `off`: { tag, start, valueStart, end } (end exclusive).
export function read(buf, off = 0) {
  const tag = buf[off];
  let len = buf[off + 1];
  let hdr = 2;
  if (len & 0x80) {
    const n = len & 0x7f;
    len = 0;
    for (let i = 0; i < n; i++) len = len * 256 + buf[off + 2 + i];
    hdr += n;
  }
  return { tag, start: off, valueStart: off + hdr, end: off + hdr + len };
}

export function children(buf, node) {
  const out = [];
  let off = node.valueStart;
  while (off < node.end) {
    const c = read(buf, off);
    out.push(c);
    off = c.end;
  }
  return out;
}

/// Raw DER of the issuer Name and the serialNumber INTEGER of an X.509 certificate.
export function certIssuerAndSerial(certDer) {
  const cert = read(certDer, 0);
  const tbs = children(certDer, cert)[0];
  const f = children(certDer, tbs);
  let i = f[0].tag === 0xa0 ? 1 : 0; // optional [0] version
  const serial = f[i];
  const issuer = f[i + 2]; // serial, signature algorithm, issuer
  return {
    serialTlv: certDer.subarray(serial.start, serial.end),
    issuerTlv: certDer.subarray(issuer.start, issuer.end),
  };
}

export function pemToDer(pem) {
  const m = /-----BEGIN CERTIFICATE-----([\s\S]+?)-----END CERTIFICATE-----/.exec(pem);
  if (!m) throw new Error('No certificate found in PEM');
  return Buffer.from(m[1].replace(/\s+/g, ''), 'base64');
}
