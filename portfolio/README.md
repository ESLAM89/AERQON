# Eslam Hessen: portfolio and dashboard

A public portfolio in English (`/en`) and Arabic (`/ar`, right to left), and a private dashboard (`/admin`) that manages everything on it. Built with Next.js, TypeScript, Tailwind CSS and Firebase.

This folder is self-contained. The Flutter project in the repository root does not depend on it, or it on that.

## Without a database

The site works on its own. Until a Firebase project is connected it shows the content of `scripts/seed-data.mjs`, projects included, and needs no environment variables. To change the text, projects or contact details, edit that file and redeploy. The contact form and the dashboard stay closed, because they need somewhere to save.

To publish it this way, follow only [step 3](#3-vercel) below and skip the variables. Connecting Firebase later switches the site to the dashboard's content, where projects start as drafts until you publish them.

## Run it on your computer

You need Node.js 22.18 or newer, and Java for the local Firebase emulators (the current Firebase tools ask for version 25). Nothing here touches a real Firebase project.

```bash
cd portfolio
npm install
cp .env.example .env.local    # then remove the # from the three EMULATOR lines
npm run emulators             # keep this running, and use a second terminal for the rest
npm run setup                 # loads the starting content
npm run create-admin          # asks for an e-mail and password
npm run dev                   # http://localhost:3000 and http://localhost:3000/admin
```

The emulators start empty each time, so run `setup` and `create-admin` again after restarting them.

## Put it online

### 1. Firebase

> **Use a new Firebase project, never the one the AERQON app uses.** Security rules belong to a whole project, and the portfolio's rules would lock AERQON's users out. `npm run setup` stops if it finds another app's data, but `firebase deploy` run from this folder would not.

In the [Firebase console](https://console.firebase.google.com):

1. Create a project.
2. **Firestore Database → Create database**, in production mode, in a location near your visitors.
3. **Authentication → Get started**, and turn on **Email/Password**. Then under **Settings → User actions**, turn **off** "Enable create (sign-up)". Other accounts get no access either way; this is a second lock.
4. **Storage → Get started**. Google asks for the pay-as-you-go **Blaze** plan here, which needs a bank card. It includes a free allowance; set a budget alert so there are no surprises.
5. **Project settings → General**: add a Web app to get the `apiKey` and `storageBucket` values.
6. **Project settings → Service accounts → Generate new private key**. This file opens everything in the project: do not share it or commit it.

### 2. Rules, content and administrator

In `.env.local`, keep the EMULATOR lines commented out and fill in the three `FIREBASE_` values. Then:

```bash
npm run setup          # publishes the security rules and loads the starting content
npm run create-admin   # creates your sign-in
```

`setup` can be run again safely: it leaves existing content alone. There is exactly one administrator, and no way to become one from the website. Running `create-admin` with another e-mail hands the dashboard to that account; running it with the same e-mail sets a new password, which is also the way back in if you forget it.

### 3. Vercel

1. Import this GitHub repository in Vercel.
2. Set **Root Directory** to `portfolio`. The build fails without this, because the repository root is the Flutter app.
3. Add the variables below, then deploy.
4. Never add the `EMULATOR` variables here.
5. After connecting a domain, update `NEXT_PUBLIC_SITE_URL` and redeploy. Search engines and shared links use it.

| Variable | Needed | Purpose |
| --- | --- | --- |
| `FIREBASE_SERVICE_ACCOUNT` | for the dashboard | **Secret.** The whole content of the private key file |
| `FIREBASE_API_KEY` | for the dashboard | Web API key, used to check the sign-in password |
| `FIREBASE_STORAGE_BUCKET` | for the dashboard | For example `my-portfolio.firebasestorage.app` |
| `NEXT_PUBLIC_SITE_URL` | with your own domain | Public address, no trailing slash. Vercel's own address is found automatically |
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

- Browsers cannot reach the database at all: the Firestore rules refuse every direct request, from visitors and signed-in accounts alike. Only the site's server reads and writes.
- Every dashboard page and action checks on the server that the session is genuine, not revoked, and belongs to the one owner named in the `private/owner` document.
- The server has full access to the database, so that check is what protects it. New dashboard code must go through `requireAdmin()` or `adminAction()`.
- A session lasts two weeks. Changing the password signs out every other device.
- Uploads are checked by their actual content after they arrive, not by file name.
- Sign-in and the contact form are rate limited; the form also has a hidden trap for bots.
- The private key is used only in server code; the build fails if a browser file imports it.

## Checks

```bash
npm run lint
npm run typecheck
npm test                 # text, CSV and file helpers
npm run test:security    # Firebase rules, as a visitor and as a stranger with an account
npm run build && npm start
ADMIN_EMAIL=... ADMIN_PASSWORD=... npm run test:e2e   # a real browser; needs the server running
```

The last two write test data and refuse to run outside the emulators. The browser tests need Chromium once: `npx playwright install chromium`. To test notifications as well, start the server with `INQUIRY_WEBHOOK_URL=http://127.0.0.1:4555/hook`.

## Where things are

| Folder | Content |
| --- | --- |
| `src/app/[locale]` | Public pages |
| `src/app/admin` | Dashboard |
| `src/components` | Interface parts: `public`, `admin`, `ui`, `shared` |
| `src/services` | Everything that writes data |
| `src/lib` | Reading content, validation, sign-in checks, SEO |
| `src/i18n` | Fixed interface text in both languages |
| `src/types/content.ts` | What each database document holds |
| `firestore.rules`, `storage.rules` | Firebase security rules |
| `scripts` | Setup, starting content, administrator |

## Limits worth knowing

- Firestore cannot search inside text, so searching and filtering inquiries or media reads all of them each time. That is fine for thousands of entries, and each one read counts towards Firebase's daily free allowance.
- If uploads fail online with a network error, the storage bucket is refusing the browser. Run `npm run setup` again and look at its "Uploads" line.
