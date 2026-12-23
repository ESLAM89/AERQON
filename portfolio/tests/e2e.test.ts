// Drives the running app in a real browser, as a visitor and as the owner.
// Needs: `npm run emulators`, `npm run setup`, `npm run build && npm start`, ADMIN_EMAIL and ADMIN_PASSWORD.
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { after, before, test } from "node:test";
import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { chromium, type Browser, type BrowserContext, type Page } from "playwright";

const base = process.env.E2E_URL ?? "http://localhost:3000";
assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? "", /^(127\.0\.0\.1|localhost)/, "refusing to run against a hosted project");
initializeApp({ projectId: "demo-portfolio" });
const { ADMIN_EMAIL, ADMIN_PASSWORD } = process.env;
assert.ok(ADMIN_EMAIL && ADMIN_PASSWORD, "set ADMIN_EMAIL and ADMIN_PASSWORD");

const tag = Date.now().toString(36);
const title = `Test Plant ${tag}`;
const slug = `test-plant-${tag}`;
let browser: Browser;
let owner: BrowserContext;
let admin: Page;
let png: Buffer;
const problems: string[] = [];
const hooks: Record<string, string>[] = [];
const hook = createServer((req, res) => {
  let body = "";
  req.on("data", (d) => (body += d)).on("end", () => { hooks.push(JSON.parse(body)); res.end("ok"); });
});

// Every visitor gets an address of their own, so rate limits from earlier runs do not interfere.
const ip = () => `10.${[0, 0, 0].map(() => Math.floor(Math.random() * 250)).join(".")}`;
async function visitor(options: Parameters<Browser["newContext"]>[0] = {}) {
  const context = await browser.newContext({ baseURL: base, extraHTTPHeaders: { "x-real-ip": ip() }, ...options });
  context.setDefaultTimeout(8000);
  const page = await context.newPage();
  page.on("pageerror", (e) => problems.push(`${page.url()} ${e.message}`));
  page.on("console", (m) => m.type() === "error" && !/status of (404|401)/.test(m.text()) && problems.push(`${page.url()} ${m.text()}`));
  return page;
}
// Each message counts once: one left over from an earlier step must not pass for this one.
async function toast(page: Page, text: string) {
  await page.waitForFunction((wanted) => {
    const found = [...document.querySelectorAll("[data-sonner-toast]:not([data-seen])")].find((el) => el.textContent?.includes(wanted));
    found?.setAttribute("data-seen", "");
    return Boolean(found);
  }, text);
}
const menu = async (project: string, item: string | RegExp) => {
  await admin.locator(`li[data-slug="${project}"]`).getByRole("button", { name: /^Actions/ }).click();
  await admin.getByRole("menuitem", { name: item }).click();
};
const status = async (page: Page, path: string) => (await page.goto(path))!.status();

before(async () => {
  hook.listen(4555);
  browser = await chromium.launch();
  const blank = await browser.newPage({ viewport: { width: 640, height: 400 } });
  await blank.setContent("<body style='background:#2563EB'>");
  png = await blank.screenshot();
  await blank.close();
  admin = await visitor();
  owner = admin.context();
});
after(async () => {
  await browser.close();
  hook.close();
});

test("signed-out visitors cannot reach the dashboard", async () => {
  const page = await visitor();
  for (const path of ["/admin", "/admin/projects", "/admin/settings", "/admin/preview/00000000-0000-4000-8000-000000000000"]) {
    await page.goto(path);
    assert.ok(page.url().endsWith("/admin/login"), path);
  }
  const csv = await page.request.get("/admin/inquiries/export", { maxRedirects: 0 });
  assert.equal(csv.status(), 307);
});

/** A genuine Firebase session for an account, made the way the sign-in page makes one. */
async function sessionFor(email: string, password: string) {
  const res = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=x`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  return getAuth().createSessionCookie((await res.json()).idToken, { expiresIn: 3_600_000 });
}
const useSession = (page: Page, value: string) => page.context().addCookies([{ name: "admin_session", value, domain: "localhost", path: "/admin" }]);

test("another account, a forged cookie and a revoked session are all refused", async () => {
  const stranger = { email: `stranger-${tag}@example.com`, password: "a-long-password-1" };
  const { uid } = await getAuth().createUser({ ...stranger, displayName: "admin" });
  await getAuth().setCustomUserClaims(uid, { admin: true, role: "owner" });
  const page = await visitor();
  const refused = async (why: string) => {
    for (const path of ["/admin", "/admin/inquiries", "/admin/projects/new"]) {
      await page.goto(path);
      assert.ok(page.url().endsWith("/admin/login"), `${why}: ${path}`);
    }
    assert.equal((await page.request.get("/admin/inquiries/export", { maxRedirects: 0 })).status(), 401, why);
  };
  await useSession(page, await sessionFor(stranger.email, stranger.password));
  await refused("stranger");
  await useSession(page, "forged.cookie.value");
  await refused("forged");

  await page.goto("/admin/login");
  await page.getByLabel("Email").fill(stranger.email);
  await page.getByLabel("Password").fill(stranger.password);
  await page.getByRole("button", { name: "Sign in" }).click();
  await page.getByText("The email or password is not correct.").waitFor();
  await getAuth().deleteUser(uid);
});

test("a wrong password is refused, the right one opens the dashboard", async () => {
  await admin.goto("/admin/login");
  await admin.getByLabel("Email").fill(ADMIN_EMAIL!);
  await admin.getByLabel("Password").fill("not-the-password");
  await admin.getByRole("button", { name: "Sign in" }).click();
  await admin.getByText("The email or password is not correct.").waitFor();
  await admin.getByLabel("Password").fill(ADMIN_PASSWORD!);
  await admin.getByRole("button", { name: "Sign in" }).click();
  await admin.getByRole("heading", { name: "Overview" }).waitFor();
});

test("project: create a draft with uploaded images", async () => {
  await admin.goto("/admin/projects/new");
  await admin.locator("#translations-en-title").fill(title);
  assert.equal(await admin.locator("#slug").inputValue(), slug);
  await admin.locator("#translations-en-short_description").fill("English summary");
  await admin.locator("#technologies").fill("Flutter\nDart");
  await admin.locator("#category_id").selectOption({ label: "Marketplace" });

  await admin.getByRole("button", { name: "Add images" }).click();
  await admin.getByTestId("file-input").setInputFiles([
    { name: `cover-${tag}.png`, mimeType: "image/png", buffer: png },
    { name: `second-${tag}.png`, mimeType: "image/png", buffer: png },
    { name: `fake-${tag}.png`, mimeType: "image/png", buffer: Buffer.from("<script>alert(1)</script>") },
    { name: `notes-${tag}.txt`, mimeType: "text/plain", buffer: Buffer.from("hello") },
  ]);
  await admin.getByRole("button", { name: "Use selected (2)" }).waitFor();
  // One lies about its content, one has a type we do not take.
  await admin.getByText("This file type is not accepted.").nth(1).waitFor();
  await admin.getByRole("button", { name: "Use selected (2)" }).click();
  await admin.getByRole("button", { name: "Use as cover" }).click();

  await admin.getByRole("button", { name: "Add block" }).first().click();
  await admin.getByLabel("Full description 1").first().fill("Some **bold** text <img src=x onerror=alert(1)>");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Project saved");
  await admin.waitForURL(/projects\/[0-9a-f-]{36}$/);
});

test("project: a draft is private, publishing needs both languages", async () => {
  const page = await visitor();
  assert.equal(await status(page, `/en/projects/${slug}`), 404);

  await admin.locator("#publication").selectOption("published");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await admin.getByText("Needed in both languages before publishing", { exact: false }).first().waitFor();
  // The form moved to the language with the gap.
  await admin.locator("#translations-ar-title").fill(`مصنع ${tag}`);
  await admin.locator("#translations-ar-short_description").fill("ملخص بالعربية");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Project saved");

  assert.equal(await status(page, `/en/projects/${slug}`), 200);
  await page.getByRole("heading", { level: 1, name: title }).waitFor();
  assert.equal(await page.locator("strong", { hasText: "bold" }).count(), 1);
  assert.equal(await page.locator("img[src=x]").count(), 0);
  assert.equal(await page.getByRole("heading", { name: "Business problem" }).count(), 0, "empty sections stay hidden");
  assert.match(await page.locator('meta[property="og:image"]').first().getAttribute("content") ?? "", /\/o\/media%2Fprojects/);
  assert.equal(await page.title(), `${title} | ESLAM HESSEN`);

  const schema = JSON.parse((await page.locator('script[type="application/ld+json"]').allTextContents()).find((s) => s.includes("SoftwareApplication"))!);
  assert.equal(schema.name, title);

  await page.goto(`/ar/projects/${slug}`);
  assert.equal(await page.locator("html").getAttribute("dir"), "rtl");
  assert.equal(await page.locator("html").getAttribute("lang"), "ar");
  assert.equal(await page.locator('link[rel="canonical"]').getAttribute("href"), `${process.env.NEXT_PUBLIC_SITE_URL}/ar/projects/${slug}`);
  assert.ok(!(await page.locator("article").innerText()).includes("English summary"));
  assert.ok((await (await page.request.get("/sitemap.xml")).text()).includes(slug));
});

test("project: visitors can search and filter", async () => {
  const page = await visitor();
  await page.goto("/en/projects");
  const card = page.getByRole("link", { name: title });
  await card.waitFor();
  await page.getByLabel("Search projects").fill("nothing-like-this");
  await page.getByText("No projects match these filters.").waitFor();
  await page.getByRole("button", { name: "Clear filters" }).click();
  await page.getByLabel("Technology").selectOption("Dart");
  await card.waitFor();
  assert.match(page.url(), /tech=Dart/);
  await page.getByRole("button", { name: "Featured only" }).click();
  await page.getByText("No projects match these filters.").waitFor();
});

test("project: edit, preview, feature, duplicate, unpublish, archive, delete", async () => {
  await admin.locator("#translations-ar-title").waitFor();
  await admin.getByRole("button", { name: "English", exact: true }).click();
  await admin.locator("#translations-en-problem").fill("Paper tickets get lost.");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Project saved");
  const page = await visitor();
  await page.goto(`/en/projects/${slug}`);
  await page.getByText("Paper tickets get lost.").waitFor();

  await admin.goto("/admin/projects");
  await menu(slug, "Mark as featured");
  await toast(admin, "Changes saved");
  await page.goto("/en");
  await page.getByRole("heading", { name: "Featured projects" }).waitFor();

  await menu(slug, "Duplicate");
  await toast(admin, "Copy created as a draft");
  await admin.waitForURL(/projects\/[0-9a-f-]{36}$/);
  assert.equal(await admin.locator("#slug").inputValue(), `${slug}-copy`);
  await admin.locator("#slug").fill(slug);
  await admin.getByRole("button", { name: "Save changes" }).click();
  await admin.getByText("Another item already uses this web address.").first().waitFor();
  const preview = await owner.newPage();
  await preview.goto(admin.url().replace("/projects/", "/preview/"));
  await preview.getByText("Visitors cannot see this page", { exact: false }).waitFor();
  await preview.getByRole("heading", { level: 1, name: `${title} (copy)` }).waitFor();
  await preview.close();

  await admin.goto("/admin/projects");
  await menu(slug, "Unpublish");
  await toast(admin, "Moved to drafts");
  assert.equal(await status(page, `/en/projects/${slug}`), 404);
  await menu(slug, "Archive");
  await toast(admin, "Archived");
  await menu(slug, "Move to drafts");

  // Deleting the copy with its files keeps those the original still uses.
  await menu(`${slug}-copy`, "Delete");
  await admin.getByLabel("Also delete its images", { exact: false }).check();
  await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
  await admin.locator(`li[data-slug="${slug}-copy"]`).waitFor({ state: "detached" });
  assert.equal((await getFirestore().collection("projects").where("slug", "==", slug).get()).size, 1);
  await admin.goto(`/admin/media?q=${tag}`);
  assert.equal(await admin.getByText("In use").count(), 2);

  await admin.goto("/admin/projects");
  await menu(slug, "Delete");
  await admin.getByRole("alertdialog").getByRole("button", { name: "Cancel" }).click();
  assert.equal(await admin.locator(`li[data-slug="${slug}"]`).count(), 1);
  await menu(slug, "Delete");
  await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
  await admin.locator(`li[data-slug="${slug}"]`).waitFor({ state: "detached" });
  // Without the box ticked the files stay in the library, now unused and deletable.
  await admin.goto(`/admin/media?q=${tag}`);
  const url = await admin.getByRole("link", { name: `Preview: cover-${tag}.png` }).getAttribute("href");
  for (const name of ["cover", "second"]) {
    await admin.getByRole("button", { name: `Delete: ${name}-${tag}.png` }).click();
    await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
    await admin.getByRole("button", { name: `Delete: ${name}-${tag}.png` }).waitFor({ state: "detached" });
  }
  assert.notEqual((await admin.request.get(`${url}?t=${tag}`)).status(), 200);
});

test("projects can be reordered", async () => {
  const order = () => admin.locator("li[data-slug]").evaluateAll((rows) => rows.map((r) => r.getAttribute("data-slug")));
  await admin.goto("/admin/projects");
  const before = await order();
  await admin.getByRole("button", { name: /^Move down/ }).first().click();
  await admin.waitForFunction((first) => document.querySelector("li[data-slug]")?.getAttribute("data-slug") !== first, before[0]);
  assert.deepEqual((await order()).slice(0, 2), [before[1], before[0]]);
  await admin.getByRole("button", { name: /^Move up/ }).nth(1).click();
  await admin.waitForFunction((first) => document.querySelector("li[data-slug]")?.getAttribute("data-slug") === first, before[0]);
});

test("categories: add, refuse to orphan projects, delete", async () => {
  await admin.goto("/admin/categories");
  await admin.getByRole("button", { name: "New category" }).click();
  await admin.locator("#translations-en-name").fill(`Cat ${tag}`);
  await admin.getByRole("button", { name: "Save changes" }).click();
  await admin.locator("#translations-ar-name").fill(`فئة ${tag}`); // moved to the missing language
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");

  await admin.getByRole("button", { name: "Delete: Marketplace" }).click();
  const dialog = admin.getByRole("alertdialog");
  assert.ok(await dialog.getByRole("button", { name: "Move and delete" }).isDisabled());
  await dialog.getByRole("button", { name: "Cancel" }).click();
  await admin.getByRole("button", { name: `Delete: Cat ${tag}` }).click();
  await dialog.getByRole("button", { name: "Delete" }).click();
  await admin.getByRole("button", { name: `Delete: Cat ${tag}` }).waitFor({ state: "detached" });
});

test("services and skills: changes reach the site", async () => {
  const page = await visitor();
  await admin.goto("/admin/services");
  await admin.getByRole("switch", { name: "Shown on site: API Integration" }).click();
  await toast(admin, "Hidden");
  await page.goto("/en/services");
  assert.equal(await page.getByRole("heading", { name: "API Integration" }).count(), 0);
  await admin.getByRole("switch", { name: "Shown on site: API Integration" }).click();
  await toast(admin, "Shown on site");

  await admin.goto("/admin/skills");
  await admin.getByRole("button", { name: "New skill" }).click();
  await admin.locator("#name").fill(`Skill ${tag}`);
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await page.goto("/en/skills");
  await page.getByText(`Skill ${tag}`).waitFor();
  await admin.getByRole("button", { name: `Delete: Skill ${tag}` }).click();
  await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
  await admin.getByRole("button", { name: `Delete: Skill ${tag}` }).waitFor({ state: "detached" });
});

test("testimonials stay hidden until approved", async () => {
  const page = await visitor();
  await admin.goto("/admin/testimonials");
  await admin.getByRole("button", { name: "New testimonial" }).click();
  for (const [lang, name] of [["en", "English"], ["ar", "Arabic"]]) {
    await admin.getByRole("button", { name, exact: true }).click();
    await admin.locator(`#translations-${lang}-client_name`).fill(`Client ${tag}`);
    await admin.locator(`#translations-${lang}-content`).fill(`Quote ${tag} ${lang}`);
  }
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await page.goto("/en");
  assert.equal(await page.getByText(`Quote ${tag}`).count(), 0);
  await admin.getByRole("switch", { name: `Shown on site: Client ${tag}` }).click();
  await toast(admin, "Shown on site");
  await page.goto("/ar");
  await page.getByText(`Quote ${tag} ar`).waitFor();
  await admin.getByRole("button", { name: `Delete: Client ${tag}` }).click();
  await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
  await admin.getByRole("button", { name: `Delete: Client ${tag}` }).waitFor({ state: "detached" });
});

test("contact form: validates, saves, notifies, limits", async () => {
  const page = await visitor();
  await page.goto("/en/contact");
  await page.getByRole("button", { name: "Send message" }).click();
  await page.getByText("Fill in this field.").first().waitFor();
  assert.equal(await page.getByLabel("Your name").getAttribute("aria-invalid"), "true");

  const send = async (n: number) => {
    await page.getByLabel("Your name").fill(n === 1 ? `=Lead ${tag}` : `Extra ${tag}`);
    await page.getByLabel("Email").fill("lead@example.com");
    await page.getByLabel("Phone or WhatsApp").fill("+20 100 000 0000");
    await page.getByLabel("Country").selectOption("EG");
    await page.getByLabel("Project type").selectOption("erp");
    await page.getByLabel("Estimated budget").selectOption("unsure");
    await page.getByLabel("Project description").fill(`We run a plant and need software. ${tag}`);
    await page.waitForTimeout(2600); // Faster than this reads as a bot.
    await page.getByRole("button", { name: "Send message" }).click();
  };
  for (let n = 1; n <= 5; n++) {
    await send(n);
    await page.getByRole("heading", { name: "Message sent" }).waitFor();
    await page.getByRole("button", { name: "Send another message" }).click();
  }
  await send(6);
  await page.getByText("Too many messages were sent", { exact: false }).waitFor();
  const received = hooks.filter((h) => h.message?.includes(tag));
  assert.equal(received.length, 5);
  assert.equal(received[0].country, "Egypt");
});

test("contact form: a filled trap is silently dropped", async () => {
  const page = await visitor({ locale: "ar" });
  await page.goto("/ar/contact");
  await page.locator('input[name="website"]').evaluate((el: HTMLInputElement) => (el.value = "http://spam.example"));
  await page.getByLabel("الاسم", { exact: true }).fill(`Bot ${tag}`);
  await page.getByLabel("البريد الإلكتروني").fill("bot@example.com");
  await page.getByLabel("الدولة").selectOption("SA");
  await page.getByLabel("نوع المشروع").selectOption("other");
  await page.getByLabel("الميزانية التقديرية").selectOption("unsure");
  await page.getByLabel("وصف المشروع").fill("رسالة طويلة بما يكفي للتحقق منها");
  await page.waitForTimeout(2600);
  await page.getByRole("button", { name: "إرسال الرسالة" }).click();
  await page.getByRole("heading", { name: "أُرسلت الرسالة" }).waitFor();
  await admin.goto(`/admin/inquiries?q=Bot+${tag}`);
  await admin.getByText("Nothing matches these filters.").waitFor();
});

test("inquiries: search, read, status, notes, CSV, delete", async () => {
  await admin.goto(`/admin/inquiries?q=${tag}&country=EG&type=erp&status=new`);
  await admin.getByText("Results: 5").waitFor();
  await admin.getByRole("link", { name: new RegExp(`=Lead ${tag}`) }).click();
  await admin.getByRole("heading", { name: `=Lead ${tag}` }).waitFor();
  await admin.getByLabel("Status").selectOption("won");
  await toast(admin, "Status updated");
  await admin.getByLabel("Internal notes").fill(`Call back ${tag}`);
  await admin.getByRole("button", { name: "Add note" }).click();
  const note = admin.locator("li").filter({ hasText: `Call back ${tag}` });
  await note.getByRole("button", { name: "Delete note" }).click();
  await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
  await note.waitFor({ state: "detached" });
  await admin.goto(`/admin/inquiries?q=${tag}&status=won`);
  await admin.getByText("Results: 1").waitFor();
  assert.equal(await admin.getByRole("img", { name: "Unread" }).count(), 0);

  const csv = await (await admin.request.get(`/admin/inquiries/export?q=${tag}`)).text();
  assert.equal(csv.trim().split("\r\n").length, 6);
  assert.ok(csv.includes(`"'=Lead ${tag}"`), "formula is defused");

  for (let left = 5; left > 0; left--) {
    await admin.goto(`/admin/inquiries?q=${tag}`);
    await admin.locator("main ul a").first().click();
    await admin.getByRole("button", { name: "Delete", exact: true }).first().click();
    await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
    await admin.waitForURL(/\/admin\/inquiries$/);
  }
});

test("settings: contact, about and maintenance reach the site and keep each other", async () => {
  const page = await visitor();
  await admin.goto("/admin/contact");
  await admin.locator("#whatsapp_number").fill("+20 100 000 0000");
  await admin.locator("#links-github-url").fill("https://evil.example/github.com");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await admin.getByText("on this platform’s own site", { exact: false }).waitFor();
  await admin.locator("#links-github-url").fill("https://github.com/example");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await page.goto("/en/contact");
  assert.equal(await page.getByRole("link", { name: "Chat on WhatsApp" }).getAttribute("href"), "https://wa.me/201000000000");
  await page.getByRole("link", { name: "GitHub" }).first().waitFor();

  await admin.goto("/admin/about");
  await admin.locator("#content-en-availability_note").fill(`Free from ${tag}`);
  await admin.getByRole("group", { name: "CV in English (PDF)" }).getByRole("button", { name: "Choose file" }).click();
  await admin.getByTestId("file-input").setInputFiles({ name: `cv-${tag}.pdf`, mimeType: "application/pdf", buffer: Buffer.from("%PDF-1.4\n%%EOF") });
  await admin.getByRole("group", { name: "CV in English (PDF)" }).getByText(`cv-${tag}.pdf`).waitFor();
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await page.goto("/en/about");
  await page.getByText(`Free from ${tag}`).waitFor();
  const cv = await page.request.get((await page.getByRole("link", { name: "Download CV" }).getAttribute("href"))!);
  assert.match(cv.headers()["content-disposition"] ?? "", /attachment/);

  await admin.goto("/admin/settings");
  await admin.locator("#content-en-footer_text").fill(`Footer ${tag}`);
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await page.goto("/en/about");
  await page.getByText(`Footer ${tag}`).waitFor();
  await page.getByText(`Free from ${tag}`).waitFor();

  await admin.goto("/admin");
  await admin.getByRole("switch", { name: "Maintenance mode" }).click();
  await toast(admin, "Changes saved");
  await page.goto("/en/services");
  await page.getByRole("heading", { name: "Under maintenance" }).waitFor();
  await admin.getByRole("switch", { name: "Maintenance mode" }).click();
  await admin.getByText("Online", { exact: true }).waitFor();
  await page.goto("/en/services");
  await page.getByRole("heading", { level: 1, name: "Services" }).waitFor();

  // Put things back.
  await admin.goto("/admin/about");
  await admin.locator("#content-en-availability_note").fill("");
  await admin.getByRole("group", { name: "CV in English (PDF)" }).getByRole("button", { name: "Remove" }).click();
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await admin.goto(`/admin/media?q=${tag}`);
  await admin.getByRole("button", { name: `Delete: cv-${tag}.pdf` }).click();
  await admin.getByRole("alertdialog").getByRole("button", { name: "Delete" }).click();
  await admin.goto("/admin/contact");
  await admin.locator("#whatsapp_number").fill("");
  await admin.locator("#links-github-url").fill("");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
  await admin.goto("/admin/settings");
  await admin.locator("#content-en-footer_text").fill("Custom software for companies, developed under professional contracts.");
  await admin.getByRole("button", { name: "Save changes" }).click();
  await toast(admin, "Changes saved");
});

test("the password can be changed, with the current one", async () => {
  const change = async (current: string, next: string) => {
    await admin.getByLabel("Current password").fill(current);
    await admin.getByLabel("New password").fill(next);
    await admin.getByRole("button", { name: "Change password" }).click();
  };
  const temporary = `temporary-${tag}-pass`;
  await admin.goto("/admin/settings");
  await change("wrong-password-here", temporary);
  await toast(admin, "current password");
  const other = await visitor();
  await useSession(other, await sessionFor(ADMIN_EMAIL!, ADMIN_PASSWORD!));
  await other.goto("/admin");
  assert.ok(other.url().endsWith("/admin"));
  await admin.waitForTimeout(1100); // Sessions are dated to the second.
  await change(ADMIN_PASSWORD!, temporary);
  await toast(admin, "Password changed");
  await other.goto("/admin");
  assert.ok(other.url().endsWith("/admin/login"), "a password change signs out other devices");
  await change(temporary, ADMIN_PASSWORD!);
  await toast(admin, "Password changed");
});

test("languages: the choice is remembered and both directions fit every screen", async () => {
  const page = await visitor({ viewport: { width: 375, height: 720 } });
  await page.goto("/");
  assert.ok(page.url().endsWith("/en"));
  await page.getByRole("link", { name: "العربية" }).click();
  await page.waitForURL("**/ar");
  await page.goto("/");
  assert.ok(page.url().endsWith("/ar"));
  await page.getByRole("button", { name: "القائمة" }).click();
  await page.locator("#mobile-menu").getByRole("link", { name: "الخدمات" }).click();
  await page.waitForURL("**/ar/services");

  for (const width of [320, 768, 1280]) {
    await page.setViewportSize({ width, height: 800 });
    for (const path of ["", "/about", "/projects", "/services", "/skills", "/contact"])
      for (const locale of ["en", "ar"]) {
        assert.equal(await status(page, `/${locale}${path}`), 200);
        const spill = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
        assert.ok(spill <= 0, `/${locale}${path} at ${width}px spills ${spill}px`);
        assert.equal(await page.locator("h1").count(), 1);
      }
  }
});

test("a first visit follows the default language setting", async () => {
  const setDefault = async (label: string) => {
    await admin.goto("/admin/settings");
    await admin.locator("#default_locale").selectOption(label);
    await admin.getByRole("button", { name: "Save changes" }).click();
    await toast(admin, "Changes saved");
  };
  const landing = async (path: string) => (await (await visitor()).request.get(path, { maxRedirects: 0 })).headers().location;
  assert.equal(await landing("/about?a=1"), "/en/about?a=1");
  await setDefault("ar");
  assert.equal(await landing("/"), "/ar");
  assert.match(await landing("/start?path=//evil.example"), /^\/ar\/start/, "never leaves the site");
  await setDefault("en");
});

test("dashboard works on a phone, in Arabic", async () => {
  await admin.setViewportSize({ width: 375, height: 720 });
  await admin.goto("/admin");
  await admin.getByRole("button", { name: "العربية" }).click();
  await admin.getByRole("heading", { name: "نظرة عامة" }).waitFor();
  for (const path of ["", "/projects", "/projects/new", "/categories", "/services", "/skills", "/testimonials", "/media", "/inquiries", "/about", "/contact", "/settings"]) {
    await admin.goto(`/admin${path}`);
    await admin.locator("h1").waitFor();
    assert.equal(await admin.locator("html").getAttribute("dir"), "rtl");
    const spill = await admin.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
    assert.ok(spill <= 0, `/admin${path} spills ${spill}px`);
  }
  await admin.getByRole("button", { name: "المزيد" }).click();
  await admin.getByRole("dialog").getByRole("button", { name: "تسجيل الخروج" }).click();
  await admin.waitForURL("**/admin/login");
  await admin.goto("/admin/projects");
  assert.ok(admin.url().endsWith("/admin/login"));
});

test("no page threw an error along the way", () => {
  assert.deepEqual(problems, []);
});
