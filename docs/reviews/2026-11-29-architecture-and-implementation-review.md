# Architecture & Implementation Review — factory_app

**Date:** 2026-11-29
**Scope:** entire Flutter app (`lib/`, 132 files / ~30.8k lines), plus `firestore.rules`, `firestore.indexes.json`, tests, tooling and repo hygiene.
**Method:** read-only source review (no code changed). Four deep dives (frames, sheets, scrap, auth/admin/salary/dashboard) plus a core-layer pass. Static analysis could not be run in the review sandbox (the Flutter SDK writes to its own cache and is read-only here); `analysis_output.txt` in the repo is stale — it still reports issues in `lib/generated/dataconnect/`, which was deleted in the Firestore migration.

---

## 1. Verdict

This is a **working, feature-complete-looking app with a genuinely good skeleton and serious debt in the three areas that matter most for a factory QC/payroll system**: server-side authorization, write-path atomicity/idempotency, and calculation correctness.

The folder structure says Clean Architecture, and some of it is real (no page imports Firestore; entities are Firestore-free; one shared `Reports`/`DocRow` query layer; one shared list shell). But the boundaries are mostly ceremonial:

- the **repository layer is 100% pass-through** (~1,400 lines of delegation across 7 repositories),
- the **model layer is dead code** (616 lines, zero importers) while mapping is hand-written in datasources,
- **business rules live in widgets** and are persisted verbatim,
- **authorization is client-side only** and the Firestore rules let any signed-in user write anything,
- the same 8-report-type CRUD design is **copy-pasted three times** (frames → sheets → scrap) for ~18.3k lines (60% of the app).

| Dimension | Score | Note |
|---|---|---|
| Layering / separation of concerns | 2/5 | Boundaries exist but are bypassed; pass-through repositories, dead models, rules in widgets |
| State management | 2/5 | One 1,200-line bloc with one global state per feature; 8 report types share one loading/error flag |
| Security & authorization | 1/5 | One wildcard rule; any signed-in user can write/delete every report, stock counter and salary record |
| Data modelling & persistence | 2/5 | Two conflicting codecs; counters are increment-only with no reconciliation; no deterministic ids |
| Business-logic correctness | 2/5 | Several spec rules not implemented or not computable from captured data; salary attribution is wrong |
| DRY / maintainability | 1/5 | 3 near-identical feature copies; 8 near-identical list pages per feature; dead pagination apparatus |
| Testing | 2/5 | Good datasource/ledger tests; "integration" tests are fake; several widget tests cannot fail; no bloc tests for sheets/scrap |
| Tooling & ops | 2/5 | No CI, no crash reporting, stale analyzer output committed, 4k lines of dead migration tooling |
| **Overall** | **2/5** | Good instincts, dangerous gaps. Fix security + write path before adding features. |

**Single most important sentence:** the app computes people's salaries from data that any authenticated user can forge, using averages that mix other operators' reports, through write paths that can double-count or silently lose reports.

---

## 2. What is genuinely good

Worth preserving through any refactor:

1. **Consistent date handling.** `dateKey()` + `parseDateKey()` (`lib/core/data/firestore_support.dart:4-22`) use `yyyy-MM-dd` strings, so range queries work lexicographically and are timezone-stable. Don't replace this.
2. **Embedded line items, not subcollections.** Production/packing line items are stored as arrays on the parent doc — reads are 1 round trip, no N+1.
3. **The stock-ledger pattern is right in principle.** Report doc + `FieldValue.increment` counters in one `WriteBatch` (`lib/core/data/stock_ledger.dart:61-89`, used at `frame_remote_datasource.dart:351-374`, `496-519`, `421-437`). The dashboard then never scans history (`stock_ledger.dart:91-114`). It just needs idempotency and reconciliation.
4. **Shared presentation chrome.** `ReportListPageShell`, `ReportCard`, `ReportDetailPage`, `PaginatedListView`, `AutoCalculatedField` genuinely kill duplication and should be the basis of the generic abstraction.
5. **Datasource-level tests are real.** `test/features/frames/frame_remote_datasource_test.dart` and `test/core/data/stock_ledger_test.dart` exercise actual read/write/ledger-reversal behaviour against `fake_cloud_firestore`. This is the best test style in the repo — extend it.
6. **Firestore indexes are declared** for the `machineNumber + date DESC` composites each list query needs (`firestore.indexes.json`).
7. **Offline persistence is enabled with an unlimited cache** (`lib/main.dart:36-39`) — correct for a factory floor with patchy Wi-Fi.
8. **Role model is multi-role already** (`AppUser.roles` list, multi-select chips in user management) — the data model supports requirements.txt; only enforcement is missing.

---

## 3. Architecture: what the code actually looks like

### 3.1 Stated vs actual

```
pages ──► bloc ──► repository (pass-through) ──► datasource (all logic) ──► Firestore
  │            │                                     ▲
  │            └── duplicate checks, derived reports, calculations
  └── totals, validations, business rules  ──────────┘  (persisted verbatim)
```

- **Domain layer** = entities + repository interfaces. Entities are clean, but `SheetRepository` imports **frames** entities (`sheet_repository.dart:1`, `sheet_remote_datasource.dart:5`). Four of eight sheet report types have no sheet entity at all.
- **Data layer** = datasources hold mapping, stock side effects, derived-report generation inputs, and (in `*_repository_impl.dart`) statistics. `getMonthlyAggregates` lives in repositories for frames, sheets and scrap — same math, three copies.
- **Presentation layer** = pages compute totals/percentages and submit them; bloc computes derived reports and persists; a few pages call `sl<...>()` directly (`report_results_page.dart:50,102,166,174`, `admin_panel_page.dart:90`).

### 3.2 Size and duplication

| Area | Lines | Share | Comment |
|---|---:|---:|---|
| `lib/core` | 3,936 | 13% | Reasonable |
| `frames` | 7,775 | 25% | 1,282-line bloc + 4,759 lines of pages |
| `sheets` | 5,795 | 19% | ~90% structural clone of frames |
| `scrap_regrind` | 4,760 | 15% | Third clone, minus some features |
| `admin` | 4,005 | 13% | 1,690-line `reference_tables_page.dart` |
| `dashboard` | 2,590 | 8% | ~10 queries per summary, dead route |
| `salary` / `auth` / `home` | 1,722 | 6% | |
| **Total `lib`** | **30,767** | | 132 files |
| Tests | 6,650 + 471 | | `integration_test/` duplicates `test/integration/` |

Measured duplication (normalising Frame/Sheet names):

| Artifact pair | Lines | Structural similarity |
|---|---:|---:|
| `sheet_reports_bloc.dart` ↔ `frame_reports_bloc.dart` | 1,150 / 1,282 | 25 identical handlers, 8 identical load handlers (~6 differing lines each) |
| `sheet_remote_datasource.dart` ↔ frame twin | 697 / 668 | ~0.92 |
| `sheet_repository_impl.dart` ↔ frame twin | 237 / 267 | ~0.88 |
| Each list page ↔ its frame twin | ~90–160 | 0.83–0.99 |
| `_generateRunningFeetReport` ↔ `_generateWeightReport` | 56 / 61 | near-verbatim |

Three blocs alone are **3,638 lines, 76 events, 48 states, 73 handlers**, and the handlers are the same eight operations repeated.

### 3.3 Dead / contradictory code (delete candidates)

| Item | Size | Why |
|---|---:|---|
| `lib/features/frames/data/models/frame_models.dart` | 376 | Zero importers (`grep` across `lib/`, `test/`) — dead since the Firestore migration |
| `lib/features/sheets/data/models/sheet_models.dart` | 240 | Zero importers |
| `lib/core/utils/date_value_codec.dart` | ~70 | Only used by the two dead model files; uses a different date codec (raw `DateTime` for `date`) that would break `dateKey` range queries if wired in |
| `lib/generated/dataconnect/**` | — | Already removed from `lib/`, still referenced by stale `analysis_output.txt` |
| `dataconnect/` + `tools/migrate` + `tools/*.sql` | ~4,086 + tooling | Cloud SQL/Data Connect migration leftovers; `firebase.json` still declares `dataconnect` |
| `analysis_output.txt` | 104 KB | Tracked stale analyzer dump referencing deleted files |
| `auth_users.json` | — | Tracked Firebase Auth emulator export **including a password hash + salt** |
| Pagination apparatus | ~300 | `hasMore`/`isLoadingMore`/`oldestLoadedStart` on 23 states, `mergeReportPage`, `onLoadMore` — never wired to any page |
| `Failure` hierarchy | 27 | `ServerFailure`/`PermissionFailure` etc. have zero references |
| `getPendingApprovals()` | — | Returns *all* health reports; there is no approval field anywhere |
| `Calculations.cappedMaintenanceDuration` | ~15 | Called only from tests; the app never caps maintenance duration |
| `AppConstants.scrapPulverizerMachines`, `scrapQualityMachines` | ~12 | Defined, never used (and the wrong lists are used instead — see §5.6) |
| `statusPending/Approved/Rejected` | 3 | No approval workflow exists |

---

## 4. P0 — must fix before this app handles real payroll

### P0-1. Firestore rules: any authenticated user can write or delete everything

```javascript
// firestore.rules:19-22  (current)
match /{collection}/{docId} {
  allow read: if signedIn();
  allow write: if adminOnly(collection) ? isAdmin() : signedIn();
}
```

`adminOnly` only protects `users` and `master_*`. That leaves **27 collections** — all frame/sheet/scrap reports, both salary collections, `stock_totals`, `stock_variants` — writable and deletable by any signed-in account. Consequences:

- An operator can edit or delete another machine's reports, reverse stock counters, or write a salary record.
- An operator can **change their own `salary_calculations`/report percentages** and inflate pay.
- `isActive` is never checked by rules; a deactivated user keeps full access until their ID token expires.
- Reads are global: every user can read every other user's phone and `fixedSalary`.

Worse, the existing rules test **codifies this as intended**:
`tools/firestore-rules-test/rules.test.js:30-36` asserts `as('op1').doc('stock_totals/frame').set(...)` **succeeds**.

**Fix (in order):**
1. Replace the wildcard with explicit `match` blocks per collection group.
2. Move roles to **custom claims** (`admin`, `plant_manager`, `frames_senior`, `sheet_senior`, `quality_packing`, `machine_operator`) set by a callable Function, so rules can use `request.auth.token.roles` (no `exists()`/`get()` per evaluation).
3. Enforce active profile: `get(/users/$(uid)).data.isActive == true`.
4. Writes: `createdBy == request.auth.uid` on create; `isAdmin() || isPlantManager() || isSeniorFor(kind)` on update; deny update when `resource.data.status == 'approved'`; deny delete for non-admins (and deny delete entirely for production details, which move stock).
5. Deny client writes to `stock_*` and `salary_*` — those should only be written by trusted code (Cloud Function or admin UI).
6. Fix the rules test to assert **denial**, and add a case per role.

### P0-2. Salary is computed from the wrong people's reports

`SalaryRemoteDataSourceImpl.getOperatorAggregates` (`lib/features/salary/data/datasources/salary_remote_datasource.dart:78-100`) queries each collection by **date only** and then averages everything in the month:

| Variable | Should be | Is |
|---|---|---|
| `a` cleaning % | average of this operator's cleaning scores | average of **all machines'** cleaning reports |
| `b` tools % | this operator's tools scores | average of **all** tools reports |
| `c` production efficiency | this operator's efficiency | filtered by `createdBy` — usually the supervisor, not the operator |
| `d` quality acceptance | this operator's packing | average of **all** packing reports |
| `e` packing efficiency | this operator's packing | average of **all** packing reports |
| `f` writing efficiency | this operator's records | correct (filtered by `operatorId`) |

The root cause is a **schema gap**: cleaning/tools/packing documents store `machineNumber` and `createdBy` (the evaluator) but no `operatorId` (the person being evaluated), so per-operator attribution is impossible today. Requirement.txt explicitly defines these as "Evaluation for: Machine operator."

Also: the weightage **labels** don't match the **usage**. `AppConstants.defaultSalaryWeightages` comments say `wC` = Machine Health (25%), `wD` = Production Efficiency (20%), `wE` = Report Writing (20%), `wF` = Quality/Packing (10%); the calculator applies `wC` to efficiency, `wD` to quality, `wE` to packing, `wF` to writing (`lib/core/utils/calculations.dart:275-295`). Either the comments or the mapping is wrong — right now 25% is assigned to a different KPI than the business thinks.

**Fix:** add `evaluatedOperatorId` to cleaning/tools/packing/quality writes, aggregate by it, and reconcile the weightage table with the business owner in writing. Then make `saveSalaryCalculation` write to a deterministic id (`salary_calculations/{operatorId}_{YYYY-MM}`) — today it uses `.add` (`:113-125`) so every recalculation appends a duplicate and `getSavedCalculation` returns an arbitrary one.

### P0-3. Stock counters can be double-counted, drift, and never reconcile

- `StockLedger.apply` uses `FieldValue.increment` (`stock_ledger.dart:74-88`) with **no idempotency key**. With offline persistence on, a retried submit replays the increment.
- Report docs get **random ids** (`Reports.add` at `firestore_support.dart:118-122`), so "one report per machine/shift/date" is only enforced by a client-side read-before-write (`frame_reports_bloc.dart:805-817`, `sheet_reports_bloc.dart:660-670`). Two devices, or a double tap, create two reports and double the stock.
- Edit = **delete then insert** (`frame_reports_bloc.dart:818-821`, `sheet_reports_bloc.dart:673-676`). Delete reverses stock and insert re-applies it — correct only if both succeed. `grep runTransaction lib/` → **0 hits**.
- Deleted/variant rows are never reconciled against reports; a single failed batch leaves counters permanently wrong, with no rebuild path.
- `StockLedger.variantDocId` slugs non-alphanumerics (`stock_ledger.dart:54-57`), so two master values that slug identically merge into one counter row.
- Sheet counters mix units: `stock_totals.totalProduced` is running **feet** while `stock_variants.produced` is **pieces** (`stock_ledger.dart:22-33, 74-88`; `dashboard_remote_datasource.dart:110`).

**Fix:** deterministic report ids (`{kind}_{machine}_{dateKey}_{shift}`), `set()` not `add()`, and a `StockLedgerEntry` doc per report (`set` keyed by report id, so replay is idempotent) with counters recomputed from entries. Add an admin-only "rebuild counters" action.

### P0-4. Multi-document writes are non-atomic; edits leave duplicate derived reports

Submitting production details performs **five sequential round trips**:

```
exists-check → delete old → insert details (+stock batch) → insert weight/running-feet → insert writing-efficiency
```

- Frames: `frame_reports_bloc.dart:799-831` → `_generateWeightReport` (`:857-917`) + `_generateWritingEfficiency` (`:919-935`).
- Sheets: `sheet_reports_bloc.dart:657-682` → `_generateRunningFeetReport` (`:1076-1131`).
- Scrap: `scrap_regrind_bloc.dart:820-846` → `_generateScrapWeightReport` (`:848-883`).

Failure between steps leaves a report with no derived rows; and because derived reports are written with random ids and **no dedupe** (`frame_reports_bloc.dart:998-1009` writes unconditionally), editing a production report leaves the old weight + writing-efficiency rows in place. Salary `c` averages then include both old and new efficiency values, and `f` double-counts submissions. Deletes never cascade to derived rows.

**Fix:** one `runTransaction` (or one `WriteBatch` with deterministic derived ids) per submit; delete/overwrite derived rows in the same transaction; mark derived rows with `sourceReportId`.

### P0-5. "Approval workflow" does not exist

README and requirement.txt describe health-report approval by the senior operator. The code has:

- no `status`/`approvedBy`/`approvedAt` field on any entity (`frame_entities.dart`, `sheet_entities.dart`, `scrap_regrind_entities.dart`);
- `getPendingApprovals()` implemented as `getMachineHealthReports()` with no filter (`frame_remote_datasource.dart:338-339`);
- the page titled **"Health Report History"** (`frame_pending_approvals_page.dart:14`) listing everything;
- `statusPending/Approved/Rejected` constants in `app_constants.dart:138-140` referenced nowhere.

**Fix:** decide the workflow, add fields, enforce transition in rules, and rename/remove the page until it's real.

### P0-6. Scrap salary (the feature the requirements spend most words on) is unreachable

`ScrapSalaryPage` only loads when `operatorId != null` (`scrap_salary_page.dart:26-38`), but the only route mounts it without a parameter (`app_router.dart:242-245`); the parameterised `/salary/:operatorId` route goes to the frames/sheets dashboard. With no operator, the page shows "Select an operator…" forever, and there is no picker. `saveSalaryCalculation`/`getSavedCalculation` for scrap have **no callers**. The scrap `a`, `b`, `g` inputs are also not attributable to an operator (same schema gap as P0-2), and the scrap quality machine list is wrong (§5.6).

### P0-7. Production efficiency is computed from fabricated durations, not captured data

The target weight should be Σ(production duration × per-hour target) (requirement.txt). Instead:

- Frames/sheets **ignore `timeOfChange`** in the generator and split a hardcoded 12 h in proportion to output weight/feet (`frame_reports_bloc.dart:863-892`; `sheet_reports_bloc.dart:1083-1108`). This makes target weight a function of output — the efficiency ratio is structurally distorted, and `Calculations.deriveProductionSegments` (the correct helper, `calculations.dart:311-343`) has **zero call sites**.
- Frames **drop `timeOfChange` entirely on write** (`frame_remote_datasource.dart:103-112` omits it, `:114-123` never reads it) even though the form collects it (`frame_production_details_form_page.dart:431-468`). Sheets do persist it (`sheet_remote_datasource.dart:118`). So frames reports are not re-computable from stored data at all.
- Maintenance weight is hardcoded `0` (`frame_reports_bloc.dart:897`, `sheet_reports_bloc.dart:1109`, `scrap_regrind_bloc.dart:855`) although health reports store `totalMaintenanceDurationHours` and the requirements define maintenance weight = c × target/hour. Scrap's `_generateScrapWeightReport` never reads the health report, so `c` is unused — the exact input the spec calls out.
- Scrap target = `(12h − 0) × rate` while maintenance weight is added to the numerator; wiring `c` in naively would double-count (see `Calculations.scrapTargetWeight`, `calculations.dart:386-396`).

**Fix:** persist `timeOfChange` for every report type, compute segments from it, read maintenance duration from the health report for the same machine/date/shift, and document the efficiency denominator.

---

## 5. P1 — high impact, fix in the same pass

### 5.1 One bloc instance per feature, one state machine for 8 report types

`FrameReportsBloc`, `SheetReportsBloc`, `ScrapRegrindBloc` are created once at the app root (`main.dart:76-81`) from `registerFactory`, so every screen mutates the same state:

- Delete handlers only update the list if the *current* state happens to be their loaded state (`frame_reports_bloc.dart:535-545` and 7 siblings) → after any submit/load elsewhere, delete succeeds in Firestore but the row stays on screen.
- Every load emits a shared `...Loading`, so a list load can blank an open form (`sheet_health_report_page.dart:77-81`) or render an empty calendar (`frame_production_calendar_page.dart:73-75`).
- `...Submitting` is shared, so a submit in one report type disables another form's button.
- `refreshWhen: state is SheetReportsSubmitted` on 6 list pages means submitting a cleaning report reloads an unrelated production list (`sheet_cleaning_report_list_page.dart:19`).

**Fix:** one bloc (or cubit) **per route**, provided in the page. If you keep a shared bloc, use `Map<ReportKind, ReportListState<T>>` instead of 8 sibling state classes.

### 5.2 Errors are unrendered in most list pages → infinite spinners

7 of 8 frames list pages and 7 of 8 sheets/scrap list pages fall through to `LoadingWidget()` for any state that isn't `Loading`/`Loaded`, including `...Error` (e.g. `frame_cleaning_report_list_page.dart:51,115`; `scrap_cleaning_report_list_page.dart:41,101`). Only the customer-rejection list and scrap salary page render errors.

`frame_pending_approvals_page.dart:44-47` goes further: it dispatches a load from a **post-frame callback inside `build`** whenever state isn't loaded, so a persistent error retries forever.

**Fix:** a single `ReportListBody<T>` with `loading / empty / error(message, retry) / data` states, and never dispatch from `build`.

### 5.3 Reads are unbounded; pagination is dead code

`Reports.list` never applies `limit()` (`firestore_support.dart:83-104`). The UI seeds a 7-day window (`report_list_page_shell.dart:60-63`) but the user can widen it to any range; each list page then loads every matching doc **including embedded line items**. `getPendingApprovals()` and the dashboard load whole collections.

At the same time: 23 `...Loaded` states carry `hasMore`/`isLoadingMore`/`oldestLoadedStart`, every load handler threads `append`, `mergeReportPage` merges pages — and **no page passes `onLoadMore`** (grep: only in `common_widgets.dart`). Users cannot page back; they must manually change the date filter.

**Fix:** implement real cursor paging (`limit(20)`, `startAfterDocument`) and wire it, or delete the apparatus. Use `count()`/`sum()` aggregates for counters. Prefer `limit` even for week views.

### 5.4 Config is a startup snapshot, loaded before authentication

`DropdownConfigProvider.load()` runs **before** `runApp` (`main.dart:44-48`) while Firestore requires `signedIn()` — on a cold start with no restored session every master query fails, the provider swallows it and sets `_loaded=false`, falling back to hardcoded defaults. Nothing reloads after sign-in. Then `FrameReportsBloc` receives the target map **by value** at DI time (`injection.dart:91-101`), so even a successful `refresh()` after an admin edit (`admin_bloc.dart:257`) never reaches an existing bloc. Admin "edit target → submit report" uses stale numbers until an app restart.

**Fix:** load config after `AuthAuthenticated`; inject the provider (not a `Map`) and read at calculation time; expose a `ValueListenable` so open forms show a "config updated" state.

### 5.5 Business rules live in widgets and are trusted by the data layer

Examples: cleaning % (`frame_cleaning_report_form_page.dart:29-36`), tools % (`frame_tools_count_form_page.dart:26-31`, unrounded), packing acceptance/efficiency (`frame_packing_report_form_page.dart:85-106`), report totals (`frame_production_details_form_page.dart:56-65`), scrap percentages (`scrap_production_details_form_page.dart:197-201`). The datasource writes them verbatim (`frame_remote_datasource.dart:360-361`), and salary later aggregates them. Nothing validates on read or write; a modified client can store `percentage: 999`.

Validation is also incomplete: end-time-before-start is accepted on health forms, packing quantities are not validated in the sheets packing page, and a line with no weight row submits a zero-weight item **and still increments stock** (`frame_production_details_form_page.dart:397-419` warns but allows).

**Fix:** a domain factory per report (`FrameProductionDetailsReport.submit(...)`) that computes totals, validates invariants and throws `ValidationFailure`; both the form preview and the datasource call it.

### 5.6 Spec drift in report inputs (verified against requirement.txt)

| Requirement | Implementation |
|---|---|
| Scrap quality machines = Frame 1–2, Sheet 3–5 | Uses `ddp.scrapMachines` (crushers/pulverizers/shredder) in `scrap_quality_report_form_page.dart:75` and its list page; the correct list `AppConstants.scrapQualityMachines` exists but is unused |
| Scrap production details = Pulverizer 1–3 only | Uses all seven machines (`scrap_production_details_form_page.dart:72`); target table only defines pulverizers |
| Multiple maintenance entries per shift | Every health form submits `entries: [entry]` (`frame_health_report_form_page.dart:83`, `sheet_health_report_page.dart:320`, `scrap_health_report_form_page.dart:282`) |
| Maintenance duration capped per item | `Calculations.cappedMaintenanceDuration` only called from tests |
| Customer rejection deducts 2× rejected weight | Copy says so (`frame_customer_rejection_form_page.dart:72,336`); datasource never touches stock or the source report (`frame_remote_datasource.dart:620-633`) |
| Weekly cleaning/tools (every Monday) | Only per-date uniqueness is enforced; weekly cadence not checked |
| Operator sees only assigned machines; cannot edit after submit | No machine scoping in any query; edit exists only for production details and only within 1 h (`report_edit_window.dart`) |

### 5.7 Permission model defined but never wired

`AppUser.canAccessFrames/canAccessSheets/canAccessMachine/canEditReport` (`user_entity.dart:27-65`) have **zero production call sites** — only `test/features/auth/widgets/role_guard_test.dart` uses them. The only runtime checks are:

- nav items (`app_router.dart:280-318`) — hides Admin from non-admins, nothing else;
- swipe-to-delete in `ReportCard` (`common_widgets.dart:155-170`) — **admin only**, which contradicts requirement.txt ("Senior operator … should be able to view and edit data of all machines").

There is no route guard on `/admin`, `/salary`, `/dashboard`, `/frames`, `/sheets`, `/scrap-regrind` (`app_router.dart:56-75` checks authentication only). `AdminPanelPage` has no role check of its own. A signed-in user with `roles: []` gets full UI access.

**Fix:** a `RoleGuard` route wrapper using the existing predicates, plus 403 pages; move the delete gate out of the presentational widget and into policy (`ReportPolicy.canDelete(user, report)`).

### 5.8 No sign-out, no session invalidation, weak password handling

- `AuthSignOutRequested` is dispatched **nowhere**; there is no logout button anywhere in the app.
- `isActive` is checked only at sign-in (`auth_remote_datasource.dart:42-45`); there is no `authStateChanges` listener, so a deactivated user stays logged in.
- `AuthIdentity.passwordFor()` prefixes `prb#` (`auth_identity.dart:9,23`) to satisfy Firebase's 6-char minimum, so a 4-character admin-set password works; there is no change/reset password flow.
- Error mapping never matches: datasource throws "Incorrect phone number or password" but the bloc looks for `'incorrect password'`, so wrong-password users see "Something went wrong" (`auth_bloc.dart:108` vs `auth_remote_datasource.dart:89`).

### 5.9 Privacy and repo hygiene

- `users` is readable by every signed-in user, including `phone` and `fixedSalary`; the dashboard loads the whole collection (`dashboard_remote_datasource.dart:22`).
- `auth_users.json` is **tracked in git** and contains a password hash + salt for `dev@factory.com`.
- `analysis_output.txt` (104 KB stale analyzer dump) is tracked; `firestore-debug.log` is present.
- `GoogleService-Info.plist`/`google-services.json` are expected for Firebase but the API key should be restricted to the app's package/SHA-1.
- App Check is activated (`main.dart:26-33`) but rules don't rely on it, and profile builds use the debug provider.

---

## 6. P2 — medium / cleanup, high ratio of value to effort

| # | Issue | Evidence | Fix |
|---|---|---|---|
| 1 | `Equatable.props` omit persisted fields, so `BlocBuilder` skips rebuilds after value-only edits | `frame_entities.dart:29-36,61-67,147,207`; `sheet_entities.dart:71,102,143,173` | Include every persisted field, or use `freezed`/records |
| 2 | `DocRow.integer/real` silently return `0` for missing/renamed fields; `!` assertions crash reads on legacy docs | `firestore_support.dart:42-72`; `frame_remote_datasource.dart:158-159`; `scrap_regrind_remote_datasource.dart:245-246` | Typed codecs that throw `DataCorruptionFailure`, or null-tolerant fields |
| 3 | Rounding inconsistent: line total rounds to 3 dp, report total doesn't; packing multiplies pre-rounded running feet; tools stores 66.666… while `Calculations` rounds | `calculations.dart:113-115,173-175`; `sheet_production_details_form_page.dart:37-40` | Keep full precision in storage; round only for display |
| 4 | `catch (e) → e.toString()` in 73 handlers leaks Firestore internals (index URLs, doc paths) to users; `Failure` classes unused | e.g. `frame_reports_bloc.dart:497-499` | Map `FirebaseException.code` once to `Failure`; log the raw error |
| 5 | Delete is fire-and-forget from a `Dismissible` `confirmDismiss`, so the row disappears optimistically even when the delete fails | `common_widgets.dart:107-118`; list pages pass `() => add(...)` | Return the future and await it; restore row on failure |
| 6 | Dashboard ≈10 unbounded queries per open; `pendingApprovals` is "health reports today"; frame weight labelled **lbs** but stored **kg**; `/dashboard` is never navigated to | `dashboard_remote_datasource.dart:16-88`; `dashboard_page.dart:107`; `app_router.dart:96-99` | Aggregate queries (`count`/`sum`), fix label, wire the tab or delete the route |
| 7 | Scrap salary weightage tab is always empty: loads `frame_sheet` only, then filters entries for `scrap` | `reference_tables_page.dart:1474,1514-1517`; `admin_bloc.dart:145` | Load both categories or reload on tab change |
| 8 | Setting a weightage to 0 silently falls back to the default (`val(v) > 0 ? … : default`) | `salary_remote_datasource.dart:55-61` | Treat missing as missing; allow 0 |
| 9 | Admin seeding does one full-collection read per row (O(n²)) and swallows all errors | `admin_remote_datasource.dart:268-289,336-347`; `master_table_seeder.dart:14-21` | In-memory existing-key set + batch writes; report per-row failures |
| 10 | Deleting a master item leaves orphan references; UI copy claims deletion is blocked | `master_tables_page.dart:240-244`; `admin_remote_datasource.dart:248-249` | Pre-delete reference check, or soft-delete |
| 11 | Reference-table edits coerce bad input to `0`; weightage sum never enforced (validator exists but unused) | `reference_tables_page.dart:645,1169,1401,1442`; `validators.dart:100` | Validate `> 0`; block save unless total = 100 |
| 12 | User creation creates the Auth account before the profile; a profile-write failure strands the account (phone can never be reused) | `admin_remote_datasource.dart:140-157` | Callable Function, or compensating delete + resume flow |
| 13 | Deep link `/report/results` casts `state.extra` blindly and crashes; no `errorBuilder` | `app_router.dart:90` | Null-check + redirect; add `errorBuilder` |
| 14 | Scrap writing-efficiency query filters `machineNumber` with the `operatorId` argument ("legacy quirk"), and a test locks the bug in | `scrap_regrind_remote_datasource.dart:452-465`; `test/.../scrap_remote_datasource_test.dart:124-134` | Add a `machineNumber` parameter; delete the quirk test |
| 15 | Forms fire unused list loads on open (one with `machineNumber: ''`, which is applied as a filter) | `sheet_health_report_page.dart:41-43`; `sheet_customer_rejection_page.dart:37-39` | Remove; keep a single load where the result is rendered |
| 16 | Silent no-op submits: `if (authState is! AuthAuthenticated) return;` with no message | all form pages, e.g. `sheet_packing_report_page.dart:69-70` | Show an error and pop to login |
| 17 | 1,690-line `reference_tables_page.dart` with two near-identical 500-line matrix engines | `reference_tables_page.dart:132-685,687-1211` | Extract `LookupMatrixPage<T>` with read/write callbacks |
| 18 | Admin error state discarded ("Something went wrong" instead of `state.message`) | `user_management_page.dart:27-34` | Render the message |

---

## 7. Testing & tooling

**What exists:** 397 test blocks / 694 assertions, 6,650 lines under `test/` + 471 lines under `integration_test/`. Datasource tests with `fake_cloud_firestore` and `Calculations` unit tests are genuine; the repository/ledger/date-range logic is covered.

**Problems:**

1. **`integration_test/` is not integration testing.** Its files are in-process, mock-free unit-style tests that duplicate `test/integration/` (two files identical, four drifted). No Firebase emulator, no device, no end-to-end flow. The harness exists (`firebase.json`, `tools/firestore-rules-test`) but isn't used.
2. **Tautological widget tests.** `test/features/frames/widgets/machine_cleaning_form_test.dart` builds its own `TextFormField`s inside the test and asserts they exist; `test/features/common/widgets/shift_packing_report_test.dart` similarly never pumps the real page. One test file states outright that it tests "simplified widgets" instead of the page.
3. **Bloc tests assert only state types** (`isA<FrameReportsSubmitted>()`), not payloads. Sheets and scrap have **no bloc tests at all**; the edit path (`replaceId`), derived-report generation, cascade delete, duplicate detection and monthly aggregation are untested.
4. **Some tests encode the bug**: salary datasource test asserts the unfiltered `a == 70`; scrap datasource test asserts the `operatorId`/`machineNumber` swap.
5. **No rules tests that assert the security posture** (the existing one asserts the holes).
6. **`coverage/lcov.info` shows 0% for sheet entities**, i.e. much of the feature code is never executed by the suite.
7. **No CI.** No `.github/workflows`; `flutter analyze` output is a stale committed file; `analysis_options.yaml` is only `include: package:flutter_lints/flutter.yaml` (no `strict-casts`/`strict-raw-types`, no extra lints).

**Recommended test pyramid:**

- Unit: `Calculations` + new `ReportFactory` invariants + salary attribution (per operator, multi-machine, month boundaries) + ledger idempotency/replay.
- Datasource: existing style, extended to edit/regenerate/cascade-delete and duplicate-id rejection.
- Bloc: per report type, list + submit + duplicate + error state.
- Widget: real pages with mocked repository — must assert that an error renders an error (not a spinner).
- Rules: `@firebase/rules-unit-testing` per role and collection, asserting both allow and deny.
- One true E2E on the Firebase emulator: login → submit production → weight auto-generated → salary reflects it.

---

## 8. Target architecture

Not a big-bang rewrite. The goal is to **remove the third copy, make the write path a single transaction, and make the domain the single source of truth**, while keeping what works (`dateKey`, embedded items, `ReportListPageShell`, `StockLedger`).

### 8.1 Report definition registry (kills ~2,500 lines per feature)

```dart
// lib/features/reports/domain/report_definition.dart
class ReportDefinition<T> {
  final String collection;            // Col.frameCleaning
  final String dateField;             // 'date'
  final String? groupField;           // 'machineNumber'
  final List<String> uniquenessKey;   // ['machineNumber','date','shift']
  final T Function(DocRow) fromRow;
  final Map<String, dynamic> Function(T) toRow;
  final StockStrategy stock;          // none | produced | packed | rejected
  final Widget Function(BuildContext, T) card;
  final List<ReportField> Function(T) detail;
}
```

Then:

- **Data:** one `ReportStore` with `list<T>(def, query)`, `find<T>(def, key)`, `submit<T>(def, report)`, `delete<T>(def, id)`; deterministic ids from `uniquenessKey`; submit = `runTransaction` { write report, apply stock delta, write/delete derived docs }.
- **State:** one `ReportListCubit<T>` per route (`AsyncValue<List<T>> + hasMore + oldestLoadedStart`), so loading/error/paging is handled once.
- **UI:** `ReportListPage<T>(definition, filters)` and `ReportFormScaffold` (date/machine/shift pickers, confirm dialog, submitting guard, error snackbar, dirty check).

Expected effect: frames 7,775 → ~3,500 lines; sheets 5,795 → ~2,200; scrap 4,760 → ~2,000, with error states and paging fixed for free.

> Do this **after** P0-1 (rules) and the write-path transaction, otherwise you'll refactor twice.

### 8.2 Domain-owned calculations

Move report construction out of widgets into per-report factories that both the form (preview) and the datasource (source of truth) call:

```dart
class FrameProductionDetails {
  static Result<FrameProductionDetailsReport> build({
    required DateTime date, required String machine, required String shift,
    required List<FrameProductionLineItem> lines, required String createdBy,
    required DateTime submittedAt, required WeightTables tables,
  }) { /* compute totals, validate zero-weight lines, timeOfChange ordering */ }
}
```

Derived reports become pure functions of (source report, config, health report): `deriveWeightReport(...)`, `deriveWritingEfficiency(...)`. That makes them unit-testable and removes the three copies in the blocs.

### 8.3 Server-side truth

- Roles → **custom claims**; rules use `request.auth.token`.
- User provisioning, salary calculation, stock rebuild, and monthly aggregate snapshots → **callable Cloud Functions** (Admin SDK), so client compromise cannot move money or invent stock.
- Rules: per-collection matches, append-only reports after the edit window, admin-only delete for stock-bearing reports, deny client writes to `stock_*`/`salary_*`.

### 8.4 Config as a live dependency

`ConfigRepository` loaded after auth, exposing `ValueListenable<Config>`. Blocs read `config.targets[...]` at calculation time rather than capturing a map at construction. Forms show a banner when config changed mid-entry.

### 8.5 Data model additions

| Field | Where | Why |
|---|---|---|
| `evaluatedOperatorId` | cleaning, tools, packing, scrap quality | per-operator salary attribution (P0-2) |
| `status`, `approvedBy`, `approvedAt` | health reports (and any approvable report) | real approval workflow (P0-5) |
| `sourceReportId`, `reportKind` | weight/running-feet/writing-efficiency rows | cascade delete + dedupe (P0-4) |
| `schemaVersion` | every report | safe migration of codecs |
| `timeOfChange` | frame production line items | target-weight computation (P0-7) |

---

## 9. Recommended sequence

| Phase | Work | Effort | Why first |
|---|---|---|---|
| **0 — Stop the bleeding (3–4 days)** | Rewrite `firestore.rules` with per-collection policies + custom claims; remove `auth_users.json`/stale analyzer output/dead migration tooling from git; add `.github/workflows/ci.yml` (`analyze`, `format`, `test`); add Crashlytics | Small | Security + visibility; everything else is built on this |
| **1 — Correctness (1.5–2 weeks)** | Deterministic ids + `runTransaction` submit/delete; cascade derived docs; `evaluatedOperatorId`; fix salary aggregation + weightage mapping; fix scrap salary page; `timeOfChange` persistence; maintenance weight from health reports; delete dead model/codec layer | Medium | Payroll and stock must be trustworthy before new features |
| **2 — Consolidation (2–3 weeks)** | `ReportDefinition` + `ReportStore` + `ReportListCubit`; `ReportFormScaffold`; migrate one report type at a time (cleaning → tools → health → production → packing → rejection), deleting each old bloc/page as it lands | Medium | Fixes error states, paging, and 60% of the LOC in one motion |
| **3 — Policy & UX (1 week)** | Route guards + 403 pages; sign-out; role-aware nav + dashboard tab; date-range/cadence validation; approval workflow end-to-end | Small–medium | Requirements compliance |
| **4 — Hardening (ongoing)** | Emulator-based integration tests; rules tests per role; `count()`/`sum()` aggregates; server-side monthly snapshots; App Check enforcement; Firebase API-key restrictions | Medium | Keeps it correct as data grows |

**Suggested first five PRs**

1. **Security:** rules + custom claims + fixed rules tests (assert denial), remove `auth_users.json`.
2. **CI:** analyze/format/test workflow + delete stale artifacts + `strict-casts` in `analysis_options.yaml`.
3. **Ids & transaction:** deterministic report ids + single-transaction submit/delete + derived-doc cascade for frames (then sheets, scrap).
4. **Salary attribution:** `evaluatedOperatorId` end-to-end + aggregate rewrite + weightage-table reconciliation + scrap salary operator picker.
5. **Dead code:** delete `*_models.dart`, `date_value_codec.dart`, pagination apparatus (or wire it), unused events, `Failure` shims.

### What *not* to change

- `dateKey` string dates and the `Reports.list` query shape.
- Embedded line items.
- The `ReportListPageShell`/`ReportCard`/`ReportDetailPage` composition.
- `StockLedger.apply` batch-with-report pattern (keep the shape, add idempotency).
- The datasource-test style — it's the best thing in the test suite.

---

## 10. Appendix — collection coverage vs current rules

`Col` defines 45 root collections. Because the rule is a two-segment wildcard, all 45 share **one** policy.

| Group | Count | Read | Write (current) | Should be |
|---|---:|---|---|---|
| `users` | 1 | any signed-in | admin | self or admin |
| `master_*` | 17 | any signed-in | admin | any active user (read), admin (write) |
| frames | 8 | any signed-in | **any signed-in** | owner/senior/admin, append-only after window |
| sheets | 8 | any signed-in | **any signed-in** | owner/senior/admin |
| scrap | 7 | any signed-in | **any signed-in** | owner/senior/admin |
| salary | 2 | any signed-in | **any signed-in** | admin/manager only; server-written |
| stock | 2 | any signed-in | **any signed-in** | server-only |

No field validation, type checks, size limits or `isActive` checks exist in any rule; `isAdmin()` costs `exists()` + `get()` per evaluation.

---

## 11. Evidence index

Key files read in full or in the cited ranges (all paths relative to repo root):

- `lib/main.dart`, `lib/core/di/injection.dart`, `lib/core/router/app_router.dart`, `lib/core/data/{collections,firestore_support,stock_ledger}.dart`, `lib/core/services/dropdown_config_provider.dart`, `lib/core/utils/{calculations,validators,report_edit_window,report_list_pagination,report_week_range,date_value_codec}.dart`, `lib/core/constants/app_constants.dart`, `lib/core/errors/failures.dart`, `lib/core/widgets/{common_widgets,report_list_page_shell}.dart`
- `lib/features/frames/{domain/entities,data/datasources,data/models,presentation/bloc,presentation/pages}`
- `lib/features/sheets/{…}`, `lib/features/scrap_regrind/{…}`
- `lib/features/{auth,admin,salary,dashboard}/…`
- `firestore.rules`, `firestore.indexes.json`, `firebase.json`, `tools/firestore-rules-test/rules.test.js`
- `test/**`, `integration_test/**`, `pubspec.yaml`, `README.md`, `requirement.txt`

Limitations: `flutter analyze` / `flutter test` could not be executed (SDK cache is read-only in this environment), so no runtime confirmation of the behavioural findings; every finding above is grounded in source (line numbers cited) rather than in observed runtime logs.
