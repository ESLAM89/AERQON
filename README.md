# AERQON

Multi-tenant SaaS (Flutter + Firebase) for ready-mix concrete plants. Arabic / RTL, offline-first.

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

## Not done yet (honest list)
Integer programming, transportation/assignment models, goal programming and EOQ safety stock from history are not implemented
(the pure-Dart layer has the LP, EOQ, reorder point and safety stock only). No credit notes, purchase returns, stock adjustments,
treasury transfers between several treasuries, PDF/Excel export, quotation stamps, branches, server-side optimisation, Arabic/English switch, dark mode.
The REST/Dio design in the supplied master prompt (Best Choice ERP, 62 endpoints) was NOT used: this app stays on Firebase by decision.
Flutter code was written without a Flutter SDK: the Dart files parse (checked with the Dart formatter) and the pure-Dart tests pass,
but `flutter analyze` and the widget code have not been run - do that first.
