# Eslam Hessen: portfolio and dashboard

A public portfolio in English (`/en`) and Arabic (`/ar`, right to left), and a private dashboard (`/admin`) that manages everything on it. Built with Next.js, TypeScript, Tailwind CSS and Supabase.

This folder is self-contained. The Flutter project in the repository root does not depend on it, or it on that.

## Run it on your computer

You need Node.js 22.18 or newer, and Docker for the local database.

```bash
cd portfolio
npm install
npx supabase start            # prints the local URL and keys
cp .env.example .env.local    # then fill in the first three values from that output
npm run create-admin          # asks for an e-mail and password
npm run dev                   # http://localhost:3000 and http://localhost:3000/admin
```

`supabase start` creates the tables and loads the starting content. `npx supabase db reset` returns to that starting point and **erases local changes**.

## Put it online

### 1. Supabase

1. Create a project at [supabase.com](https://supabase.com), and keep its database password.
2. Send the tables, rules, storage buckets and starting content to it:

   ```bash
   npx supabase login
   npx supabase link --project-ref YOUR_PROJECT_REF
   npx supabase db push --include-seed
   ```

   `--include-seed` is for the first time only. For later updates use `npx supabase db push`.
3. In **Authentication → Sign In / Providers**, turn **off** "Allow new users to sign up" and set the minimum password length to 12. Accounts other than the owner get no access either way; this is a second lock.
4. Copy the project URL, the publishable key and the secret key from the project's API settings.

### 2. First administrator

There is exactly one administrator, and no way to become one from the website. Put the online project's URL and secret key in `.env.local`, then run:

```bash
npm run create-admin
```

Without a terminal: create the user in **Authentication → Users → Add user** (tick "Auto confirm"), then run this in the SQL editor:

```sql
select public.set_owner('the-email-you-used');
```

Running either again with another e-mail hands the dashboard to that account and removes the previous one.

### 3. Vercel

1. Import this GitHub repository in Vercel.
2. Set **Root Directory** to `portfolio`. The build fails without this, because the repository root is the Flutter app.
3. Add the variables below, then deploy.
4. After connecting a domain, update `NEXT_PUBLIC_SITE_URL` and redeploy. Search engines and shared links use it.

| Variable | Needed | Purpose |
| --- | --- | --- |
| `NEXT_PUBLIC_SUPABASE_URL` | yes | Project URL |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | yes | Public key, limited by the database rules |
| `SUPABASE_SECRET_KEY` | yes | **Secret.** Server only: stores contact messages and counts rate limits |
| `NEXT_PUBLIC_SITE_URL` | yes | Public address, no trailing slash |
| `RESEND_API_KEY`, `INQUIRY_EMAIL_FROM`, `INQUIRY_EMAIL_TO` | no | E-mail for each new inquiry, through [Resend](https://resend.com) |
| `INQUIRY_WEBHOOK_URL` | no | Sends each inquiry as JSON to Zapier, Make, n8n or similar |

Inquiries are always saved in the dashboard, even when a notification fails.

### 4. Before you share the link

- **Contact & social:** WhatsApp number, e-mail, social links. They start empty, and empty ones are not shown.
- **About page:** photo, CV files, biography.
- **Skills:** check that the starting list describes you.
- **Projects:** AERQON, MIXORA, NOLOOP and QUDRA are drafts with only basic text. Complete and publish them.

## Manage projects from your phone

1. Open `/admin/login` in the phone's browser. "Add to Home Screen" gives it an icon.
2. Tap **Projects**, then **New project**.
3. Fill in the title and short description, switch to **Arabic** at the top, and do the same. The web address is made from the English title.
4. In **Images**, tap **Add images** and pick from your gallery or camera. Tap **Use as cover** on the best one; the arrows change the order.
5. Under **Publishing**, choose **Published** and save. The site updates immediately. Publishing is refused until both languages have a title and short description.

The **⋯** button on each project holds preview, duplicate, publish, unpublish, archive, feature and delete. The arrows set the order on the site. Deleting always asks first, and keeps the images in the media library unless you choose otherwise.

Images can be JPG, PNG, WebP, AVIF or GIF up to 10 MB; documents are PDF up to 20 MB. **Uploaded files can be opened by anyone who has their address**, including files in drafts, so do not upload anything confidential.

## How it is protected

- The administrator is one row in a table the API cannot reach. Every dashboard page and action checks it on the server, and the database checks it again on every row (row level security).
- Visitors can read only published content. Inquiries and notes are never readable without the owner's session.
- Uploads are checked by their actual content after they arrive, not by file name.
- Sign-in and the contact form are rate limited; the form also has a hidden trap for bots.
- The secret key is used only in server code; the build fails if a browser file imports it.

## Checks

```bash
npm run lint
npm run typecheck
npm test                 # text, CSV and file helpers
npm run test:security    # database rules, as a visitor and as a stranger with an account
npm run build && npm start
ADMIN_EMAIL=... ADMIN_PASSWORD=... npm run test:e2e   # a real browser; needs the server running
```

The last two write test data, so run them against the local database only. The browser tests need Chromium once: `npx playwright install chromium`. To test notifications as well, start the server with `INQUIRY_WEBHOOK_URL=http://127.0.0.1:4555/hook`.

## Where things are

| Folder | Content |
| --- | --- |
| `src/app/[locale]` | Public pages |
| `src/app/admin` | Dashboard |
| `src/components` | Interface parts: `public`, `admin`, `ui`, `shared` |
| `src/services` | Everything that writes data |
| `src/lib` | Reading content, validation, sign-in checks, SEO |
| `src/i18n` | Fixed interface text in both languages |
| `supabase/migrations` | Tables, rules, functions, storage |
| `supabase/seed.sql` | Starting content |

After changing the database, add a new file in `supabase/migrations` and refresh the types with `npx supabase gen types typescript --local > src/types/database.ts`.
