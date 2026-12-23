import assert from "node:assert/strict";
import { test } from "node:test";
import { checkFile, sniffExtension } from "../src/lib/media.ts";
import { contrast, csvCell, likePattern, slugify, toCsv } from "../src/lib/text.ts";

test("slugify makes clean addresses", () => {
  assert.equal(slugify("AERQON – Plant Manager!"), "aerqon-plant-manager");
  assert.equal(slugify("  Café & Co. "), "cafe-and-co");
  assert.equal(slugify("نظام"), "");
  assert.match(slugify("x ".repeat(200)), /^(x-)*x$/);
});

test("CSV cells cannot run as formulas or break rows", () => {
  assert.equal(csvCell('=HYPERLINK("http://x")'), `"'=HYPERLINK(""http://x"")"`);
  assert.equal(csvCell("+20 100"), `"'+20 100"`);
  assert.equal(csvCell("a\nb"), '"a\nb"');
  assert.equal(csvCell(null), '""');
  assert.ok(toCsv([["مرحبا"]]).startsWith("\uFEFF"));
});

test("search terms cannot escape the filter", () => {
  assert.equal(likePattern('a",id.eq.1'), '"%a\\",id.eq.1%"');
  assert.equal(likePattern("50%"), '"%50\\\\%%"');
});

test("files are recognised by content", () => {
  assert.equal(sniffExtension(new Uint8Array([0x89, 0x50, 0x4e, 0x47])), "png");
  assert.equal(sniffExtension(new TextEncoder().encode("<svg onload=x>")), null);
  assert.equal(sniffExtension(new TextEncoder().encode("%PDF-1.7")), "pdf");
  assert.equal(checkFile({ type: "image/svg+xml", size: 10 }), "fileType");
  assert.equal(checkFile({ type: "image/png", size: 11 * 1024 * 1024 }), "fileSize");
  assert.equal(checkFile({ type: "application/pdf", size: 10 }, "image"), "fileType");
});

test("contrast follows WCAG", () => {
  assert.equal(Math.round(contrast("#000000", "#ffffff")), 21);
  assert.ok(contrast("#2563EB", "#ffffff") >= 4.5);
});
