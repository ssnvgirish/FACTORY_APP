# Implementation Log

Sequenced remediation of the findings in `docs/reviews/2026-11-29-architecture-and-implementation-review.md`. One iteration at a time; each is verified before the next starts.

## Iteration 1 — Firestore security rules (P0-1) ✅

**Changed**
- `firestore.rules` — replaced the single wildcard (`allow write: if signedIn()`) with per-collection policies:
  - `users` — self-read (so deactivation is still detectable at sign-in) + active-user read; admin-only write.
  - `master_*` — active-user read, admin-only write (the `/{collection}/{docId}` wildcard now *denies* any collection that isn't `master_*`).
  - every frame/sheet/scrap report collection — active-user read; create only when `createdBy`/`operatorId` equals the caller's app identity (`users/{authUid}.uid`, the normalized phone), the machine number is well-formed, the date matches `yyyy-MM-dd`, and the caller's role allows that machine (manager > section senior > packing supervisor for packing > machine operator limited to `assignedMachines`). Update/delete is manager/senior-only, except production-details can be deleted by the owner inside the 1-hour edit window (matching the app's delete+recreate edit flow).
  - `salary_calculations` / `scrap_salary_calculations` — manager-only write; active-user read (read is left open until the router is role-guarded, a later iteration).
  - `stock_totals` / `stock_variants` — active-user read/write with a shape check (report writes still need client-side stock increments in the same batch; server-side ownership of counters is tracked as a follow-up).
- `tools/firestore-rules-test/rules.test.js` — rewritten from 3 assertions (which *encoded* the permissive behaviour) to 25 allow/deny cases covering ownership, machine scoping, senior boundaries, packing-supervisor scope, edit window, deactivation, role escalation, salary writes, and the actual report+stock batch shape.

**Verification**
- `firebase emulators:exec --only firestore "node --test tools/firestore-rules-test/rules.test.js"` → **25/25 pass**.
- `flutter pub get` (restored a stale package graph; 20 firestore-dependent test files were failing to compile in the review sandbox before this).
- `flutter test` → **435/435 pass** (baseline before the Dart write-path changes begin).

**Known remaining risk (documented, not a regression)**
- A pre-existing report whose `createdBy` does not equal the author's `users/{authUid}.uid` (data drift) can no longer be owner-edited, though managers/seniors can still moderate it and it stays readable. Confirm no such drift before deploying.
- Machine-scoped *reads* are not yet enforced (rules cannot filter list queries); this is a client + query-shape change in a later iteration.

**Next:** Iteration 2 — deterministic document ids + single-transaction submit/delete with derived-report cascade for frame production details (P0-3, P0-4, P0-7 groundwork).

## Iteration 2 — Atomic, idempotent production-details write path (frames) (P0-3, P0-4, partial P0-7) ✅

**Changed**
- `lib/core/data/firestore_support.dart` — added a shared `slug()` helper for deterministic doc ids.
- `lib/core/data/stock_ledger.dart` — added `StockLedger.applyTx(...)`, a read-modify-write transaction variant that writes plain numbers (not `FieldValue.increment`) so it also works in test fakes and is idempotent across transaction retries.
- `lib/features/frames/data/datasources/frame_remote_datasource.dart`
  - Production details, production weight, and writing-efficiency docs now use **deterministic ids** keyed by `machine + date + shift`.
  - `submitProductionDetailsReport(...)` now writes the report + stock delta + weight report + writing-efficiency in **one `runTransaction`**, reversing any doc it replaces (edit or duplicate) so a retry/duplicate submit cannot double-count stock.
  - `deleteProductionDetailsReport(...)` cascades: reverses stock and deletes the derived weight + writing-efficiency docs in the same transaction.
  - `timeOfChange` is now persisted on frame production line items (previously collected then silently dropped).
- `lib/features/frames/domain/repositories/frame_repository.dart` + impl — `submitProductionDetailsReport` now accepts `weightReport`, `writingEfficiency`, `replaceId`.
- `lib/features/frames/presentation/bloc/frame_reports_bloc.dart` — the production submit no longer does 5 sequential writes; `_deriveWeightReport`/`_deriveWritingEfficiency` are now pure functions whose results are committed atomically.
- `firestore.rules` — derived weight/running-feet and writing-efficiency docs now allow owner delete inside the 1-hour edit window (needed because the edit transaction deletes the old derived docs).

**Verification**
- `flutter test` → **439/439 pass** (added 4 datasource regression tests: idempotent resubmit, edit-via-replaceId, cascade delete, timeOfChange round-trip; updated 2 bloc stubs to the new signature).
- `flutter analyze lib test` → no new issues (5 pre-existing deprecation infos only).
- `firebase emulators:exec ... rules.test.js` → **27/27 pass** (added owner edit-window delete tests for derived reports).

**Note / follow-up**
- The efficiency formula (proportional 12-hour split + hardcoded 0 maintenance weight) is intentionally unchanged here and marked `TODO(P0-7)` — fixing it needs the health-report maintenance duration and a confirmed target formula; that's a separate iteration.
- Legacy derived weight/efficiency docs created before this change had random ids and cannot be cascade-deleted (no link); they'll need a one-time cleanup when convenient.
- Only **frames** is done; sheets and scrap still use the old non-atomic path — that's the next iteration.

## Iteration 3 — Atomic/idempotent write path for sheets and scrap ✅

**Changed**
- `lib/features/sheets/**` — ported the frames transaction pattern:
  - `sheet_remote_datasource.dart`: deterministic ids (`machine+date+shift`) for sheet production details, running-feet, and writing-efficiency; `submitProductionDetailsReport(report, {runningFeetReport, writingEfficiency, replaceId})` now writes the report + stock delta (read-modify-write via `StockLedger.applyTx`) + running-feet + efficiency in one `runTransaction`; `deleteProductionDetailsReport` cascades.
  - `sheet_repository.dart`/impl and `sheet_reports_bloc.dart`: `_deriveRunningFeetReport`/`_deriveWritingEfficiency` are now pure functions committed atomically (no more 4-step delete→insert→derive→derive).
- `lib/features/scrap_regrind/**` — same treatment (scrap production details has no stock, so the transaction is details + weight + efficiency):
  - deterministic ids + single `runTransaction` submit, cascade delete, `_deriveWeightReport`/`_deriveWritingEfficiency` pure.

**Verification**
- `flutter test` → **441/441 pass** (added sheets + scrap idempotency/cascade regression tests).
- `flutter analyze lib test` → no new issues.
- Firestore rules tests → **27/27 pass**.

**Note**
- The efficiency formula is still the old proportional-split + hardcoded-0-maintenance (marked `TODO(P0-7)`) across all three features — deferred to a dedicated iteration.
- All three features now share the identical write-path shape; this is the natural seam for the future `ReportDefinition`/`ReportStore` consolidation.

## Iteration 4a — Salary persistence + scrap salary page reachable ✅

**Changed**
- `lib/features/salary/data/datasources/salary_remote_datasource.dart` — `saveSalaryCalculation` now writes to a deterministic id (`{operatorId}_{YYYY-MM}`) via `set`, so recalculation overwrites instead of appending duplicate `salary_calculations` rows.
- `lib/features/scrap_regrind/data/datasources/scrap_regrind_remote_datasource.dart` — same deterministic-id save for scrap salary.
- `lib/features/scrap_regrind/presentation/pages/scrap_salary_page.dart` — added an operator dropdown (loaded from the users collection, filtered to active machine operators) so the previously-unreachable scrap salary page actually loads a calculation; auto-selects when there is exactly one operator.

**Verification**
- `flutter test` → **443/443 pass** (added "saving twice does not duplicate" tests for both salary and scrap).
- `flutter analyze lib test` → no new issues.

**Blocked for decision (see message to user):**
- Weightage label/usage mismatch (wC is labelled "Machine Health" but applied to production efficiency) — needs the business to confirm which mapping is authoritative before payroll math changes.
- How the evaluated operator should be captured for cleaning/tools/packing/quality reports (auto-derive from machine assignment vs an explicit picker in each form).

## Iteration 4b — Salary operator attribution + weightage labels ✅

**Business decisions confirmed by the user:**
- Weightages: keep the current math; fix the labels/comments to match it.
- Evaluated operator: auto-derive from the report's machine via `users.assignedMachines` (no schema/UI change).

**Changed**
- `lib/core/constants/app_constants.dart` + `lib/core/utils/master_table_seeder.dart` — corrected the wC/wD/wE/wF labels to match what `Calculations.totalSalaryMultiplier` actually applies them to (Production Efficiency / Quality Acceptance / Packing Efficiency / Report Writing Efficiency). No number changed.
- `lib/features/salary/data/datasources/salary_remote_datasource.dart` — `getOperatorAggregates` now attributes cleaning/tools/packing averages to the operator via their `assignedMachines` (was factory-wide). `c` stays `createdBy == operatorId`, `f` stays `operatorId`.
- `lib/features/scrap_regrind/data/datasources/scrap_regrind_remote_datasource.dart` — `getMonthlyAggregates` attributes a/b/e/g via assigned machines and `f` via `operatorId` (was: only the *first* assigned machine).
- `lib/features/{frames,sheets}/data/repositories/*_repository_impl.dart` + interfaces + `report_results_page.dart` — the operator-wise report aggregates now take `assignedMachines` and filter cleaning/tools/packing by machine (was: `createdBy == operatorId`, which returned ~0 for those variables because the evaluator is the senior operator, not the operator).

**Verification**
- `flutter test` → **443/443 pass** (salary test updated to assert machine-scoped attribution with a second machine explicitly excluded).
- `flutter analyze lib test` → no new issues.

**Still open (deferred, tracked in review):**
- The efficiency *formula* (proportional 12-hour split, maintenance weight = 0) remains `TODO(P0-7)` across frames/sheets/scrap.
- Legacy duplicate `salary_calculations` rows created before the deterministic-id fix still exist; new saves are deduped but a one-time cleanup was not run.

## Iteration 5 — Config reactivity + load-after-auth ✅

**Changed**
- `lib/main.dart` — config now also reloads on `AuthAuthenticated` (a fresh install that couldn't read Firestore while signed-out picks up backend master tables after login, instead of staying on defaults). One broadcast auth stream is shared by the router and this listener.
- `lib/core/router/app_router.dart` — `AppRouter` accepts an optional pre-broadcast `authStream` so it doesn't fight other listeners over the bloc's single-subscription stream.
- `lib/features/frames/presentation/bloc/frame_reports_bloc.dart` / `sheets/.../sheet_reports_bloc.dart` — `frameTargets`/`sheetTargets` changed from a captured `Map` to a `Map Function()`, read at derivation time, so admin edits to target tables now take effect without an app restart.
- `lib/core/di/injection.dart` — passes `() => sl<DropdownConfigProvider>().frameTargets` / `.sheetTargets`.

**Verification**
- `flutter test` → **443/443 pass** (updated 6 test files' constructor args to the closure form).
- `flutter analyze lib test` → no new issues.

## Iteration 6 — Dead-code removal + CI ✅

**Changed**
- Removed dead code (zero importers): `lib/features/frames/data/models/frame_models.dart`, `lib/features/sheets/data/models/sheet_models.dart`, `lib/core/utils/date_value_codec.dart` (~686 lines total).
- Removed tracked artifacts: `analysis_output.txt` (stale analyzer dump) and `auth_users.json` (Firebase Auth export containing a password hash + salt); added both to `.gitignore`.
- Added `.github/workflows/ci.yml` — Flutter analyze + test job and a Firestore-rules emulator job.

**Verification**
- `flutter test` → **443/443 pass**; `flutter analyze lib test` → 0 errors/warnings (5 pre-existing deprecation *infos* in `reference_tables_page.dart`, left as-is because they are not in remediation scope); Firestore rules → **27/27 pass**.

**Remaining follow-ups (recorded in the review doc, not blocking):**
- Efficiency formula (proportional 12h split + maintenance weight = 0) is still `TODO(P0-7)` across frames/sheets/scrap — needs the health-report maintenance duration wired in and a confirmed target formula.
- Machine-scoped *reads* are not enforced (rules can't filter list queries) — a client/query-shape change.
- Stock counters are still client-written (server-side ownership via Cloud Function is the follow-up).
- Admin reference-table UX: weightage-sum enforcement, per-row `>0` validation, orphaned-master-reference check.
- Dashboard reads are unbounded (count/sum aggregation queries + a nav link are pending).
- Legacy `salary_calculations` duplicates and orphaned derived reports predating the deterministic-id change would benefit from a one-time cleanup.

## Re-review pass (post-commit) — 2 regressions found and fixed ✅

Fresh review of the committed work found two bugs introduced by the earlier iterations (both in code paths only partly covered by the original tests):

1. **`StockLedger.applyTx` violated Firestore's "all reads before writes" rule.** It read+set each variant doc inside the same loop, so a production report with 2+ distinct line items would fail the transaction (`Firestore transactions require all reads to be executed before all writes`). The single-line-item tests masked it. Fixed to read every counter doc first, then write. Added a multi-variant regression test (`test/features/frames/frame_remote_datasource_test.dart`).
2. **Production-details `update` rule denied the operator's own edit.** After deterministic ids, a same-shift edit overwrites the same doc id (an *update*), but `allow update` was manager/senior only — so a machine operator could no longer edit within the 1-hour window. Added the owner edit-window branch to `update` for frame/sheet/scrap production details, and added rules tests for owner update inside/outside the window.

**Verification after fixes**
- `flutter test` → **444/444 pass**; `flutter analyze` → 0 errors/warnings (5 pre-existing infos); Firestore rules → **29/29 pass**.

## Iteration 7 — Efficiency target formula (P0-7) ✅

**Changed**
- `lib/core/utils/calculations.dart` — `deriveProductionSegments` now carries `density` (so targets resolve by `section|density`, matching the target tables).
- `lib/features/frames/presentation/bloc/frame_reports_bloc.dart` — `_deriveWeightReport` builds target from the operator's `timeOfChange` segments instead of splitting 12 hours proportionally to produced weight.
- `lib/features/sheets/presentation/bloc/sheet_reports_bloc.dart` — same for running feet (thickness/density segments).
- `lib/features/scrap_regrind/presentation/bloc/scrap_regrind_bloc.dart` — production weight now credits maintenance weight from the machine-health report (`c` hours × target/hour) and keeps the full 12-hour shift target (requirement §5), so a full-rate operator with maintenance still scores 100%.

**Assumption recorded (payroll-relevant):**
- Frames/sheets still credit **zero** maintenance weight — their salary model (README) has no maintenance variable, so only the target formula was corrected there. Scrap's maintenance credit follows requirement.txt §5 exactly.

**Verification**
- `flutter test` → **447/447 pass** (added: density propagation in segment derivation; scrap full-rate-with-maintenance = 100% formula test).
- `flutter analyze lib test` → no new issues.

## Iteration 8 — Machine-scoped reads ✅

**Changed**
- Added `lib/core/utils/machine_access.dart` — `allowedMachines(context, machines)` returns the subset of machines the current user may view; a machine operator with no broader role is restricted to `assignedMachines`.
- `lib/core/widgets/report_list_page_shell.dart` — the shared list chrome now:
  - restricts the machine dropdown to the operator's assigned machines (no "All machines" for restricted operators),
  - auto-selects the first assigned machine so the query is always server-scoped to one of their machines (never "all machines"),
  - shows an access message (and issues no query) when the operator has no machine in that section.

**Verification**
- `flutter test` → **449/449 pass** (added shell tests: restricted operator auto-selection + no-access message).
- `flutter analyze lib test` → 0 errors/warnings (5 pre-existing deprecation infos).

**Still open (small, follow-up):**
- Form machine dropdowns and the calendar/monthly drill-down pages still list all machines; they are write-side/server-enforced and secondary views respectively, so they were left out of this pass.

## Iteration 8b — Machine-scoped forms + calendar/monthly views ✅

**Changed**
- `lib/core/widgets/report_calendar_view.dart` — `MachineCalendarScaffold` (production/maintenance/packing calendars) now restricts the machine selector to the operator's assigned machines and auto-selects the first; shows an access message when the operator has none in that section.
- 17 form pages (frames/sheets/scrap) and `frame_machine_monthly_page.dart` — machine dropdowns now use `allowedMachines(context, …)` instead of the full `ddp.*Machines` list.
- The two sheet forms that defaulted to `ddp.sheetMachines.first` now default to the operator's first allowed machine.

**Verification**
- `flutter test` → **449/449 pass**; `flutter analyze lib test` → no new issues.

**Note**
- Admin-only pages (`reference_tables_page.dart`, `user_management_page.dart`) intentionally still show all machines.

## Iteration 9 — Dashboard labels + nav link ✅

**Changed**
- `lib/features/dashboard/**` — renamed the misleading `pendingApprovals` metric to `healthReportsToday` (there is no approval workflow) across entity, datasource, page, and tests; the card now reads "Health Reports Today".
- `lib/features/dashboard/presentation/pages/dashboard_page.dart` — fixed "Today's Frames" unit from `lbs` to `kg`.
- `lib/core/router/app_router.dart` — managers/admins now get a `Dashboard` tab in the bottom nav (previously the `/dashboard` route was unreachable).

**Verification**
- `flutter test` → **449/449 pass**; `flutter analyze lib test` → no new issues.

**Left for a follow-up (needs care, not done here):**
- The dashboard still issues ~10 read round trips (including a full `users` read just to count operators). Converting these to `count()`/aggregate queries and scoping the summary by machine is a larger change with fake-emulator implications.

## Iteration 10 — Dashboard read-cost optimization ✅

**Changed**
- `lib/features/dashboard/data/datasources/dashboard_remote_datasource.dart` — `getDashboardSummary` now uses Firestore aggregate queries instead of loading documents:
  - operator counts via `count()` (total + `isActive`), so the dashboard no longer reads every user document (which includes phone numbers and fixed salaries);
  - "health reports today" via `count()` on a date range;
  - efficiency averages via `average('efficiencyPercentage')` over the week index.
- Production-details week (per-day chart + today totals) and stock counters remain document reads (the chart needs per-row values).

**Verification**
- `flutter test` → **449/449 pass** (the dashboard datasource test now exercises `count()`/`average()` through the fake).
- `flutter analyze lib test` → no new issues.

**Effect**
- The previously-unbounded `users` read (all operator PII) is gone, and health/efficiency are now index-only aggregates. Remaining reads are bounded (7-day production details) or single-document (stock counters).
