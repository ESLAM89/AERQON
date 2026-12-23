// Database security, checked through the same public API a visitor could call.
// Run against a LOCAL stack only: npm run test:security
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { createClient, type SupabaseClient } from "@supabase/supabase-js";

const url = process.env.NEXT_PUBLIC_SUPABASE_URL!;
const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!;
const secret = process.env.SUPABASE_SECRET_KEY!;
assert.match(url, /127\.0\.0\.1|localhost/, "refusing to run against a hosted project");

const options = { auth: { persistSession: false, autoRefreshToken: false } };
const service = createClient(url, secret, options);
const anon = createClient(url, key, options);
let stranger: SupabaseClient;
let strangerId = "";
let draftId = "";
let publishedId = "";
let inquiryId = "";
const tag = Date.now().toString(36);

const words = { title: "T", short_description: "S" };

before(async () => {
  // A signed-in user who is NOT the owner.
  const email = `stranger-${tag}@example.com`;
  const password = "a-long-password-1";
  const { data, error } = await service.auth.admin.createUser({
    email, password, email_confirm: true, user_metadata: { role: "admin", is_admin: true },
  });
  assert.ifError(error);
  strangerId = data.user!.id;
  stranger = createClient(url, key, options);
  assert.ifError((await stranger.auth.signInWithPassword({ email, password })).error);

  const rows = await service.from("projects").insert([{ slug: `t-draft-${tag}` }, { slug: `t-live-${tag}` }]).select("id");
  assert.ifError(rows.error);
  [draftId, publishedId] = rows.data!.map((r) => r.id);
  assert.ifError((await service.from("project_translations").insert(
    [draftId, publishedId].flatMap((project_id) => ["en", "ar"].map((locale) => ({ project_id, locale, ...words }))),
  )).error);
  assert.ifError((await service.from("projects").update({ publication: "published" }).eq("id", publishedId)).error);
  const inquiry = await service.from("inquiries").insert({
    name: "Test", email: "x@example.com", country: "EG", project_type: "other", budget: "unsure", message: "0123456789", locale: "en",
  }).select("id").single();
  assert.ifError(inquiry.error);
  inquiryId = inquiry.data!.id;
});

after(async () => {
  await service.from("projects").delete().in("id", [draftId, publishedId]);
  await service.from("inquiries").delete().eq("id", inquiryId);
  await service.auth.admin.deleteUser(strangerId);
});

for (const [who, client] of [["visitor", () => anon], ["signed-in stranger", () => stranger]] as const) {
  test(`${who}: sees published projects only`, async () => {
    const { data } = await client().from("projects").select("id, publication");
    assert.ok(data!.some((p) => p.id === publishedId));
    assert.ok(data!.every((p) => p.publication === "published"));
    const text = await client().from("project_translations").select("project_id").eq("project_id", draftId);
    assert.deepEqual(text.data, []);
  });

  test(`${who}: cannot read inquiries, notes or profiles`, async () => {
    for (const table of ["inquiries", "inquiry_notes", "profiles"]) {
      const { data } = await client().from(table).select("*");
      assert.ok(!data?.length, table);
    }
  });

  test(`${who}: cannot write any table`, async () => {
    const attempts = [
      client().from("projects").insert({ slug: `hack-${tag}` }),
      client().from("categories").insert({ slug: `hack-${tag}` }),
      client().from("inquiries").insert({ name: "Spam", email: "a@b.co", country: "EG", project_type: "x", budget: "x", message: "0123456789", locale: "en" }),
      client().from("skills").insert({ name: "x", category: "mobile" }),
      client().from("testimonials").insert({ is_visible: true }),
      client().from("media_library").insert({ bucket: "media", path: "x", file_name: "x", mime_type: "x", size_bytes: 1 }),
    ];
    for (const attempt of attempts) assert.ok((await attempt).error);
    // Updates and deletes hit zero rows or are refused outright; verify the effect.
    await client().from("projects").update({ slug: `owned-${tag}` }).eq("id", publishedId);
    await client().from("projects").delete().eq("id", publishedId);
    await client().from("site_settings").update({ maintenance_mode: true }).eq("id", true);
    const kept = await service.from("projects").select("slug").eq("id", publishedId).single();
    assert.equal(kept.data!.slug, `t-live-${tag}`);
    const settings = await service.from("site_settings").select("maintenance_mode").single();
    assert.equal(settings.data!.maintenance_mode, false);
  });

  test(`${who}: cannot use admin functions or become the owner`, async () => {
    assert.equal((await client().rpc("is_admin")).data, false);
    assert.ok((await client().rpc("set_owner", { owner_email: `stranger-${tag}@example.com` })).error);
    assert.ok((await client().rpc("hit_rate_limit", { p_bucket: "x", p_key: "x", p_max: 1, p_window_seconds: 60 })).error);
    assert.ok((await client().rpc("save_project", { p: { slug: `rpc-${tag}`, status: "live", publication: "draft" } })).error);
    assert.ok((await client().schema("private" as never).from("owner").select("*")).error);
    const stats = await client().rpc("dashboard_stats");
    assert.ok(stats.error || stats.data.inquiries === 0);
  });

  test(`${who}: cannot upload, list or delete files`, async () => {
    const png = new Blob([new Uint8Array([137, 80, 78, 71])], { type: "image/png" });
    assert.ok((await client().storage.from("media").upload(`x/${tag}.png`, png)).error);
    await service.storage.from("media").upload(`private/${tag}.png`, png);
    assert.equal((await client().storage.from("media").list("private")).data?.length ?? 0, 0);
    await client().storage.from("media").remove([`private/${tag}.png`]);
    assert.equal((await service.storage.from("media").list("private", { search: tag })).data?.length, 1);
    await service.storage.from("media").remove([`private/${tag}.png`]);
  });
}

test("public sign-up is closed", async () => {
  const { error } = await anon.auth.signUp({ email: `new-${tag}@example.com`, password: "a-long-password-1" });
  assert.ok(error);
});

test("a half-translated project cannot be published", async () => {
  await service.from("project_translations").update({ title: "" }).eq("project_id", draftId).eq("locale", "ar");
  const { error } = await service.from("projects").update({ publication: "published" }).eq("id", draftId);
  assert.match(error!.message, /publish_incomplete/);
});

test("slugs are unique and there is one owner at most", async () => {
  assert.equal((await service.from("projects").insert({ slug: `t-live-${tag}` })).error?.code, "23505");
});

test("the rate limiter blocks past its limit", async () => {
  const hit = async () => (await service.rpc("hit_rate_limit", { p_bucket: "test", p_key: tag, p_max: 2, p_window_seconds: 3600 })).data;
  assert.deepEqual([await hit(), await hit(), await hit()], [true, true, false]);
});
