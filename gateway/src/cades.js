// CAdES-BES detached signature (CMS SignedData) as required by the Egyptian e-invoice system:
// signed attributes contentType, signingTime, messageDigest and signingCertificateV2; the signed
// content (the canonical serialization) is not embedded.
import { createHash } from 'node:crypto';

import { certIssuerAndSerial, ctx, int, NULL, octet, oid, seq, set, setOf, tlv, utcTime } from './der.js';

const OID = {
  data: '1.2.840.113549.1.7.1',
  signedData: '1.2.840.113549.1.7.2',
  contentType: '1.2.840.113549.1.9.3',
  messageDigest: '1.2.840.113549.1.9.4',
  signingTime: '1.2.840.113549.1.9.5',
  signingCertificateV2: '1.2.840.113549.1.9.16.2.47',
  sha256: '2.16.840.1.101.3.4.2.1',
  rsaEncryption: '1.2.840.113549.1.1.1',
  ecdsaWithSha256: '1.2.840.10045.4.3.2',
};

const attr = (type, value) => seq(oid(type), set(value));

/**
 * @param {Buffer} content   bytes that are signed (UTF-8 of the ETA serialization)
 * @param {{certDer: Buffer, keyType: 'rsa'|'ec', sign: (data: Buffer) => Promise<Buffer>|Buffer}} signer
 *        `sign` must return SHA256withRSA (PKCS#1 v1.5) or ECDSA-SHA256 (DER) over `data`.
 * @returns {Promise<string>} base64 DER of the CMS ContentInfo, the value ETA expects in signatures[].value
 */
export async function cadesBes(content, signer, signingTime = new Date()) {
  const { certDer } = signer;
  const { issuerTlv, serialTlv } = certIssuerAndSerial(certDer);
  const digest = createHash('sha256').update(content).digest();
  const certHash = createHash('sha256').update(certDer).digest();

  // ESSCertIDv2 (default hash algorithm sha256 is omitted) with IssuerSerial
  const issuerSerial = seq(seq(ctx(4, issuerTlv)), serialTlv);
  const signingCertV2 = seq(seq(seq(octet(certHash), issuerSerial)));

  const attrs = [
    attr(OID.contentType, oid(OID.data)),
    attr(OID.signingTime, utcTime(signingTime)),
    attr(OID.messageDigest, octet(digest)),
    attr(OID.signingCertificateV2, signingCertV2),
  ];
  const signedAttrsSet = setOf(attrs); // what is actually signed (tagged as SET)
  const signature = Buffer.from(await signer.sign(signedAttrsSet));
  const signedAttrsImplicit = Buffer.concat([Buffer.from([0xa0]), signedAttrsSet.subarray(1)]); // [0] IMPLICIT

  const sigAlg = signer.keyType === 'ec' ? seq(oid(OID.ecdsaWithSha256)) : seq(oid(OID.rsaEncryption), NULL);
  const signerInfo = seq(
    int(1),
    seq(issuerTlv, serialTlv),
    seq(oid(OID.sha256)),
    signedAttrsImplicit,
    sigAlg,
    octet(signature),
  );
  const signedData = seq(
    int(1),
    set(seq(oid(OID.sha256))),
    seq(oid(OID.data)), // detached: no eContent
    tlv(0xa0, certDer), // certificates [0] IMPLICIT SET OF Certificate
    set(signerInfo),
  );
  return seq(oid(OID.signedData), ctx(0, signedData)).toString('base64');
}
