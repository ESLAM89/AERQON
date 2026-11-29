// ETA canonical serialization: the exact text that is hashed and signed.
// Keys upper-cased and quoted; each array element is prefixed with the array's property name;
// scalars are quoted as text. `signatures` is never part of the serialized document.
import { createHash } from 'node:crypto';

export function etaSerialize(value) {
  if (value === null || value === undefined) return '""';
  if (Array.isArray(value)) return value.map(etaSerialize).join('');
  if (typeof value === 'object') {
    let out = '';
    for (const [key, v] of Object.entries(value)) {
      if (key === 'signatures') continue;
      const name = `"${key.toUpperCase()}"`;
      if (Array.isArray(v)) {
        out += name;
        for (const el of v) out += name + etaSerialize(el);
      } else {
        out += name + etaSerialize(v);
      }
    }
    return out;
  }
  return `"${String(value)}"`;
}

export const sha256Hex = (data) => createHash('sha256').update(data).digest('hex');

/// SHA-256 (hex) of the canonical serialization; the same value the AERQON app computes.
export const etaHash = (doc) => sha256Hex(Buffer.from(etaSerialize(doc), 'utf8'));
