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

## Status
Built: auth, station join, roles, production (pours/tickets), customers, suppliers, treasury, warehouse,
equipment, HR (attendance, payroll, advances, leaves), licensing, offline, backup.
Not yet: Excel export, cube-test report, quotation forms with stamps, approvals, reports, AI/WhatsApp.
Code was written without a Flutter SDK in the build environment: run `flutter analyze` first.
