# AERQON

Multi-tenant SaaS ERP (Flutter + Firebase) for ready-mix concrete companies. Arabic / RTL, offline-first, multi-branch,
banks & reconciliation, Egyptian e-invoice (ETA), Excel / PDF export to Drive or the company cloud.

## Setup
```bash
flutter create . --org com.aerqon --project-name aerqon   # generates android/ ios/ (keeps lib/)
flutter pub get
dart pub global activate flutterfire_cli
flutterfire configure                                      # creates lib/firebase_options.dart
firebase deploy --only firestore:rules,firestore:indexes
flutter run
```
Android: set `android:label="AERQON"` in `AndroidManifest.xml`, `minSdkVersion 23`.
Auth: enable Email/Password and Google in Firebase Console (add SHA-1 for Google).

## Platform developer console
Create **one document by hand** in the Firebase console: Firestore -> collection `platformAdmins` -> document id = your user UID
(Authentication -> Users -> copy the UID), with any field (e.g. `name`). Then *Account -> Developer console* appears:
every company, activate a paid plan until a date, extend a trial, remove the ticket cap, suspend, modules, and every member's
job / status / detailed permissions. Deploy the rules after pulling: `firebase deploy --only firestore:rules`.

## Operations added in v0.4
Unique ticket numbers per branch, paid leave never deducted (unpaid leave on its own line), cheque photos and notes,
weighbridge tare / gross / net and supply-ticket photo, notifications centre, daily summary, financial edits with
four-eyes approval (finance manager / auditor / station manager) and edit history, stock counts approved by the station manager,
work orders accepted by operators, customer balances and monthly statement, per-person permissions, app lock (PIN + Face ID /
fingerprint), attendance import from fingerprint devices (CSV / Excel / ZKTeco attlog.dat).
Phone push notifications (when the app is closed) need Firebase Cloud Functions (Blaze plan); today they show inside the app.

## Windows / Android build tips
* Flutter **3.47+** is required (`material_ui`).
* Project on a different drive than the Flutter / pub cache (e.g. `D:`): if Kotlin fails with
  "Could not close incremental caches" or "Failed connecting to the daemon", add to `android/gradle.properties`:
  `kotlin.incremental=false` and `kotlin.compiler.execution.strategy=in-process`, then `cd android; .\gradlew --stop; cd ..; flutter clean`.

## Offline & sync
Firestore persistence is on; every save is a batched write that is queued locally and synced when the
network returns. The sync badge shows synced / syncing / offline. Owners can export a JSON backup
(More -> Backup) and share it to Drive/WhatsApp.

## Licensing (trial and paid features)
Station document `stations/{id}`:

| field | meaning |
|---|---|
| `plan` | `trial` / `paid` / `suspended` (no field = legacy station, full access) |
| `trialDays`, `createdAt` | trial length (7) and start |
| `limits.maxTickets` | ticket cap during trial (50) |
| `paidUntil` | Timestamp, end of paid period |
| `features` | array of unlocked add-ons: `finance`, `inventory`, `fleet`, `hr` |

**Selling a feature:** when the customer pays, open the station in Firebase Console and set
`plan = paid`, `paidUntil = <date>`, `features = [...]`. The app unlocks instantly (live listener).
Customers send a request from *Subscription* (`stations/{id}/upgradeRequests`); you see it in the console.
Clients cannot edit license fields (rules forbid it). Trial = one per account (`trials/{uid}`);
expiry is checked in the app (clock-rollback protected) and in Firestore rules (server time).
The 50-ticket cap is enforced in the app only. For a payment webhook / admin panel, add a Cloud Function
that writes these fields.

## Roles
`generalManager, manager, lab, operations, storekeeper, qualityManager, accountant, fleet, reports, support, execution, viewer`.
New users join with the station code; the manager approves and assigns jobs (Users screen).
Enforcement is in `firestore.rules` (mirrors `StationRole.can`).

## Modules (Firebase, offline-first)
Production (pours / tickets), customers, suppliers, treasury, expenses, cheques (collect/return posts to treasury),
quotations, pump bookings, warehouse, equipment/fuel/maintenance, HR (attendance, payroll, advances, leaves),
lab (cube tests) and mix designs, monthly financial report, users & roles, subscription, backup.

## Mixora Intelligence (التحليل واتخاذ القرار)
`lib/features/intelligence/domain/` is pure Dart (no Flutter) and has its own tests: `dart test_dart/run_tests.dart`.
It uses only the station's own records and lists what is missing instead of guessing:
* material cost per m3 from weighted purchase prices x mix design quantities
* contribution per customer (revenue - material cost only; never labelled net profit)
* reorder point / EOQ (lead time, order cost, holding cost are typed by the user and labelled as assumptions)
* production plan: linear programming (simplex) over stock and open-pour demand, with status optimal / unbounded / invalid
* what-if scenarios and price sensitivity (nothing is written to the database)
* recommendations with approval workflow (pending, approved, rejected, executed) - owner only, never auto-executed

## ERP design (v0.3)
* **App launcher by category** (`/apps`, `lib/core/modules/catalog.dart`): sales, production & quality, purchasing & stores,
  finance & banks, tax & e-invoice, fleet, HR, analytics, admin. Locked apps (not in the plan) show a lock and open the plan screen.
* **Responsive shell**: phones get a 4-tab bottom bar (home, apps, production, account); from 1000 px wide (tablet / desktop / web)
  an ERP sidebar lists every category. Light / dark / system theme (Account screen). Cairo font bundled in `assets/fonts` (offline + PDF).
* **Jobs grouped into departments** (`RoleCategory` in `roles.dart`) in the role picker and the users screen.
* Built with `material_ui` / `cupertino_ui` (the packages that replace `flutter/material.dart` since Flutter 3.47).

## SaaS for large companies
* Plans `starter` / `business` / `enterprise` (`kPlans` in `app_config.dart`). Station fields set by the platform owner:
  `tier`, `features[]`, `limits.maxUsers`, `limits.maxBranches` (0 = unlimited). The users screen blocks approvals past the seat limit.
* **Branches** (`stations/{id}/branches`, feature `multiBranch`): branch switcher in every app bar; operational documents
  (tickets, pours, treasury, invoices, bank movements, expenses...) are stamped with `branchId` and filtered per branch;
  "all branches" is the consolidated view. Master data (customers, suppliers, materials, banks) stays company-wide.
* **Company profile** `stations/{id}/settings/company`: legal name, tax registration number, commercial register, activity code,
  address, invoice prefix, default VAT, ETA environment and signing gateway URL.

## Banks and reconciliation (feature `banking`)
* `bankAccounts` (running `balance`), `bankTx` (movements), `bankStatementLines` (imported statements).
* Deposits / withdrawals, transfers treasury <-> bank <-> bank, customer receipts and supplier payments by transfer,
  cheques collected into a bank account, expenses / fuel / maintenance / advances paid from a bank.
* Statement import from CSV or Excel of any Egyptian bank (Arabic or English headers, debit/credit or signed amount, day-first dates).
* Automatic reconciliation (amount + date tolerance + reference), approve matches, book bank charges from unmatched lines.
  Pure Dart in `lib/features/banking/domain/reconcile.dart`.

## Tax and Egyptian e-invoice (feature `einvoice`)
* Sales invoices, credit and debit notes with multi-line items, discounts, VAT (T1) and withholding (T4); lines can be imported
  from uninvoiced production tickets (no double counting: only taxes / extra lines are added to the customer balance).
* `lib/features/einvoice/domain/tax.dart` (pure Dart, tested): totals, ETA v1.0 JSON document, validation in Arabic
  (RIN, activity code, addresses, person ID from 50,000 EGP, item codes, credit-note references), ETA canonical serialization + SHA-256.
* Submission goes through the **signing gateway in `gateway/`** (Node.js, no required dependencies): it runs on the company PC
  that holds the e-seal USB token, signs CAdES-BES through PKCS#11, submits to ETA and returns the UUID. See `gateway/README.md`.
  Background: ETA requires every document to be **signed with the company's e-signature token / HSM**, which a phone cannot do.
  The app posts `{tenantId, invoiceId, environment, hash, document}` with the user's Firebase ID token to
  `{etaGatewayUrl}/documents` and expects `{submissionId, uuid, longId, status}`; `GET {etaGatewayUrl}/documents/{uuid}` refreshes the status.
  The gateway (a Cloud Function + signer service, or a commercial ETA integrator) holds the ETA client id/secret and the token.
  Without a gateway: export the unsigned ETA JSON from the invoice and sign it with the ETA desktop tool.
* Tax invoice PDF (Arabic) with QR to the ETA public link once accepted; monthly VAT return worksheet (output - input VAT, withholding).
* Purchases record VAT rate, VAT amount and the supplier invoice number (input VAT).

## Export on every screen
Every list / statement / report has an export button: **Excel (RTL sheet), PDF (Arabic), CSV** to
* the share sheet (save to device, WhatsApp, OneDrive, Dropbox...),
* **Google Drive** (folder `AERQON`, `drive.file` scope; enable the Drive API in the Google Cloud project of the Firebase app),
* **company cloud archive** in Firebase Storage (`storage.rules`), listed in *Documents archive*.
Deploy: `firebase deploy --only firestore:rules,firestore:indexes,storage`.

## Tests
`dart run test_dart/run_tests.dart` (optimizer / analytics) and `dart run test_dart/erp_tests.dart`
(tax engine, ETA document / validation / serialization, VAT return, CSV, statement parsing, reconciliation, Excel / PDF export).
`cd gateway && npm test` (signing gateway). `flutter analyze` reports no issues and `flutter build web --release` compiles (Flutter 3.50).

## Not done yet (honest list)
* The signing gateway is tested against a mock ETA, OpenSSL and a SoftHSM token, but has not submitted to the real ETA yet:
  start with `ETA_ENV=preprod` and one invoice.
* Firestore / Storage rules were edited but not run in the emulator (no Firebase project attached here): test them before deploying.
* Live bank APIs (Open Banking) and online payment gateways are not connected; banks work through statement import.
* E-receipt (B2C POS receipts), Arabic/English switch, credit notes for purchases, purchase returns, stock adjustments,
  integer / transportation models are not implemented.
* The REST/Dio design of the supplied master prompt (Best Choice ERP, 62 endpoints) is not used: the app stays on Firebase by decision.
* The UI was compiled and analysed but not exercised on a device against a real Firebase project.
