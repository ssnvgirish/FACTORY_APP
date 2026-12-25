# SQL Connect Removal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax. Do the tasks in order. Tasks marked **GATE** need the owner's explicit "yes" in chat before you run them.

**Goal:** Stop paying for Cloud SQL by shutting down both instances and SQL Connect, leaving Firestore as the only database.

**Architecture:** The app already uses only Firestore and Firebase Auth. What remains is: deploy the secured Firestore rules, prove the app works, stop SQL (reversible), wait, delete SQL (permanent), then remove leftover files.

**Tech Stack:** Flutter, Firestore, Firebase CLI, Node scripts in `tools/migrate`.

This plan replaces Tasks 13 and 14 of `2026-11-23-cloudsql-to-firestore-migration.md` and the "Decommission" part of `2026-11-23-cutover-checklist.md`.

**Run with** `2026-12-25-release-deployment.md`. Its first section gives the order. The Firestore app must be on every phone before Task 4 here.

## Verified state on 2026-12-25

| Item | State |
|---|---|
| App code in `lib/` | Firestore only; no SQL Connect package or calls. Merged to `main` |
| Data | 533 of 533 SQL records match Firestore field by field; stock totals match |
| Firestore writes since the 2026-11-23 migration | None, so the new app has not yet been used for real work |
| Firestore indexes | 23 of 23 live |
| Firestore rules | **Live rules are from 2026-11-23, not the secured version in the repo** |
| Cloud SQL `prabitha-operations-service` (asia-south1) | Running, billed. Holds `fdcdb`, the old app database |
| Cloud SQL `prabitha-operations-instance` (asia-southeast1) | Running. Only the default `postgres` database; not linked to the app |
| SQL Connect services | `prabitha-operations-service` in asia-south1 and in asia-southeast1 |
| Backups on both instances | Off |
| `flutter test` | 449 pass |

## Global Constraints

- **Never run `node index.js` without `--dry-run` or `--verify-only`.** It overwrites Firestore documents, stock counters and passwords with old SQL values. The older checklist's advice to re-run it is wrong once the new app is in use.
- Never run `firebase deploy` without `--only`. While `firebase.json` has a `dataconnect` key, a full deploy can recreate SQL resources.
- Project is always `prabitha-operations`. Run commands from the repo root unless a step says otherwise.
- Never print, commit or paste passwords, phone numbers or export files.
- If actual output differs from "Expected", stop and report. Do not improvise a fix.
- Stage only the files named in each commit step. The working tree has unrelated owner changes.
- Firebase commands need network access outside the sandbox.

---

### Task 1: Deploy the secured Firestore rules (GATE)

**Files:** none changed; deploys `firestore.rules`.

- [ ] **Step 1: Test the rules**

```bash
firebase emulators:exec --only firestore --project demo-factory "node --test tools/firestore-rules-test/rules.test.js"
```
Expected: `fail 0`.

- [ ] **Step 2: Ask the owner:** "Deploy the secured Firestore rules to production?" Wait for yes.

- [ ] **Step 3: Deploy**

```bash
firebase deploy --only firestore:rules --project prabitha-operations
```
Expected: `Deploy complete!`

Rollback: Firebase console → Firestore → Rules → history → restore the 2026-11-23 version.

---

### Task 2: Owner checks the new app (GATE, done by people)

Give the owner this list and wait for every item to be confirmed.

- [ ] Every phone in the factory has the Firestore build. Older builds stop working at Task 4.
- [ ] Admin and one operator can log in with their usual phone number and password.
- [ ] One frame, one sheet and one scrap report can be submitted and appear in their lists.
- [ ] Deleting a test production report moves dashboard stock back.
- [ ] An operator cannot open or change what their role should not allow.
- [ ] The salary page opens for a frame operator and a sheet operator.

If an item fails, stop. SQL is still running, so nothing is lost.

---

### Task 3: Final comparison and archive

**Files:**
- Uses: `tools/migrate/compare.js` (read-only), `tools/migrate/export.js`
- Creates outside the repo: `~/Documents/prabitha-sql-archive-2026/`

- [ ] **Step 1: Compare**

```bash
cd tools/migrate && node compare.js; echo "exit $?"; cd ../..
```
Expected: `missing=0`, then `SAFE: Firestore holds everything SQL holds.` and `exit 0`.

`firestoreOnly` above 0 and "stock differs" are normal once new reports exist.
`DIFF` or `MISSING` lines can come from records edited or deleted in the new app during Task 2. Show the lines to the owner and continue only if they recognise every one. Any other `MISSING` line means someone still uses the old app: stop.

- [ ] **Step 2: Export all tables**

```bash
cd tools/migrate && node export.js; cd ../..
```
Expected: one line per table, then `Exported to …/tools/migrate/export`.

- [ ] **Step 3: Remove passwords and move the archive out of the repo**

```bash
node -e "
const fs=require('fs'),f='tools/migrate/export/User.json';
const rows=JSON.parse(fs.readFileSync(f)).map(({password,...rest})=>rest);
fs.writeFileSync(f,JSON.stringify(rows));
console.log('users',rows.length,'with password',rows.filter(r=>'password' in r).length);"
mv tools/migrate/export ~/Documents/prabitha-sql-archive-2026
cp dataconnect/schema/schema.gql ~/Documents/prabitha-sql-archive-2026/
chmod -R go-rwx ~/Documents/prabitha-sql-archive-2026
rm -rf tools/migrate/.tmp
ls ~/Documents/prabitha-sql-archive-2026 | wc -l
```
Expected: `users 7 with password 0`, then `53` or more files. The archive still has names, phones and salaries, so the owner should keep it private and make a second copy.

---

### Task 4: Stop both SQL instances (GATE, reversible)

**Files:**
- Create: `tools/migrate/cloud.js`

**Interfaces:**
- Produces: `node cloud.js status | stop | start | delete-services --yes | delete-instances --yes`, used again in Task 5.

- [ ] **Step 1: Create `tools/migrate/cloud.js`**

```js
'use strict';
// Controls the old Cloud SQL instances and SQL Connect services.
//   node cloud.js status
//   node cloud.js stop | start               reversible
//   node cloud.js delete-services --yes      permanent
//   node cloud.js delete-instances --yes     permanent; instances must be stopped
const { firestoreSettings } = require('./credentials');

const PROJECT = 'prabitha-operations';
const INSTANCES = ['prabitha-operations-service', 'prabitha-operations-instance'];
const SERVICES = ['asia-south1', 'asia-southeast1']
  .map((l) => `projects/${PROJECT}/locations/${l}/services/prabitha-operations-service`);
const SQL = `https://sqladmin.googleapis.com/v1/projects/${PROJECT}`;
const FDC = 'https://firebasedataconnect.googleapis.com/v1';

const { auth } = firestoreSettings(PROJECT);
const call = async (url, method = 'GET', data) => (await auth.request({ url, method, data })).data;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function find(url) {
  try { return await call(url); } catch (e) {
    if (e.response && e.response.status === 404) return null;
    throw e;
  }
}

async function wait(url, done) {
  for (let i = 0; i < 120; i++) {
    const op = await call(url);
    if (done(op)) {
      if (op.error) throw new Error(JSON.stringify(op.error));
      return;
    }
    await sleep(5000);
  }
  throw new Error(`Timed out: ${url}`);
}
const waitSql = (op) => wait(`${SQL}/operations/${op.name}`, (o) => o.status === 'DONE');

async function status() {
  for (const name of INSTANCES) {
    const i = await find(`${SQL}/instances/${name}`);
    console.log(`instance ${name}: ${i ? `${i.state} activation=${i.settings.activationPolicy}` : 'not found'}`);
  }
  for (const name of SERVICES) {
    console.log(`service ${name.split('/')[3]}: ${(await find(`${FDC}/${name}`)) ? 'exists' : 'not found'}`);
  }
}

async function setPolicy(activationPolicy) {
  for (const name of INSTANCES) {
    await waitSql(await call(`${SQL}/instances/${name}`, 'PATCH', { settings: { activationPolicy } }));
  }
}

async function deleteServices() {
  for (const name of SERVICES) {
    if (!(await find(`${FDC}/${name}`))) continue;
    const op = await call(`${FDC}/${name}?force=true`, 'DELETE');
    await wait(`${FDC}/${op.name}`, (o) => o.done);
  }
}

async function deleteInstances() {
  for (const name of INSTANCES) {
    const i = await find(`${SQL}/instances/${name}`);
    if (!i) continue;
    if (i.settings.activationPolicy !== 'NEVER') throw new Error(`${name} is not stopped; refusing to delete`);
    await waitSql(await call(`${SQL}/instances/${name}`, 'DELETE'));
  }
}

async function main() {
  const [cmd, flag] = process.argv.slice(2);
  const actions = {
    status: async () => {},
    stop: () => setPolicy('NEVER'),
    start: () => setPolicy('ALWAYS'),
    'delete-services': deleteServices,
    'delete-instances': deleteInstances,
  };
  if (!actions[cmd]) throw new Error('Unknown command; see the top of this file');
  if (cmd.startsWith('delete') && flag !== '--yes') throw new Error('Permanent. Add --yes to confirm.');
  await actions[cmd]();
  await status();
}

main().catch((e) => { console.error(e.message); process.exitCode = 1; });
```

- [ ] **Step 2: Check it reads correctly**

```bash
cd tools/migrate && node cloud.js status; cd ../..
```
Expected: both instances `RUNNABLE activation=ALWAYS`, both services `exists`.

- [ ] **Step 3: Ask the owner:** "Stop both SQL instances? This can be undone with one command." Wait for yes.

- [ ] **Step 4: Stop**

```bash
cd tools/migrate && node cloud.js stop; cd ../..
```
Expected: both instances show `activation=NEVER`.

- [ ] **Step 5: Owner opens the app** and confirms login, dashboard and saving a report still work.

Rollback: `node cloud.js start` in `tools/migrate`.

- [ ] **Step 6: Commit**

```bash
git add tools/migrate/cloud.js tools/migrate/compare.js docs/superpowers/plans/2026-12-25-sql-connect-removal.md
git commit -m "chore: add SQL Connect shutdown tooling and plan"
```

A stopped instance no longer bills for compute, but storage and the reserved IP address still cost money. Charges end fully only after Task 5.

---

### Task 5: Delete SQL permanently (GATE, cannot be undone)

Wait about 7 days of normal factory use after Task 4.

- [ ] **Step 1: Confirm all of these with the owner**
  - The app has worked normally since SQL was stopped.
  - The archive from Task 3 exists: `ls ~/Documents/prabitha-sql-archive-2026/User.json`
  - The owner replies "yes, delete both SQL instances permanently".

- [ ] **Step 2: Delete SQL Connect services, then the instances**

```bash
cd tools/migrate && node cloud.js delete-services --yes && node cloud.js delete-instances --yes; cd ../..
```
Expected at the end: both instances and both services `not found`.

- [ ] **Step 3: Owner checks billing.** Google Cloud console → Billing → Reports, group by SKU. Cloud SQL should drop to zero for days after the deletion. Also add a small budget alert.

Stay on the Blaze plan: Firestore has the same free daily allowance there (50,000 reads, 20,000 writes, 20,000 deletes), and only usage above it is charged.

---

### Task 6: Remove leftovers from the repo

**Files:**
- Delete: `dataconnect/`, `tools/migrate/`, `tools/sql/`, `tools/output/`, `tools/MIGRATION_README.md`, `tools/run_dataconnect_migration.sh`, `tools/seed_interactive.exp`, `tools/seed_data.sql`, `tools/seed_master_tables.sql`, `tools/generate_schema_diagram.dart`
- Modify: `firebase.json`, `README.md`, `lib/core/constants/app_constants.dart` (one comment), `docs/superpowers/plans/2026-11-23-cutover-checklist.md`
- Keep: `tools/firestore-rules-test/`, `tools/gen_indexes.js`

- [ ] **Step 1: Tag the last commit that has the old files**

```bash
git tag pre-sql-removal
```

- [ ] **Step 2: Delete**

```bash
git rm -r -q dataconnect tools/migrate tools/sql tools/output tools/MIGRATION_README.md \
  tools/run_dataconnect_migration.sh tools/seed_interactive.exp tools/seed_data.sql \
  tools/seed_master_tables.sql tools/generate_schema_diagram.dart
rm -rf dataconnect tools/migrate tools/sql tools/output
```

- [ ] **Step 3: Edit the config and docs**

```bash
node -e "
const fs=require('fs');
const edit=(f,pairs)=>{let s=fs.readFileSync(f,'utf8');for(const [a,b] of pairs){if(!s.includes(a))throw Error(f+': not found: '+a);s=s.replace(a,b);}fs.writeFileSync(f,s);};
edit('firebase.json',[['\"dataconnect\":{\"source\":\"dataconnect\"},','']]);
JSON.parse(fs.readFileSync('firebase.json','utf8'));
edit('README.md',[
 ['(Auth + Data Connect) backend','(Auth + Cloud Firestore) backend'],
 ['4. Deploy the Data Connect schema and connector configuration.','4. Deploy Firestore rules and indexes: \`firebase deploy --only firestore\`.'],
 ['through the app/admin flows or connector-backed scripts','through the admin screens'],
]);
edit('lib/core/constants/app_constants.dart',[['stored in Cloud SQL via Firebase DataConnect','stored in Cloud Firestore']]);
edit('docs/superpowers/plans/2026-11-23-cutover-checklist.md',[['# Firestore cutover checklist','# Firestore cutover checklist\n\n> Superseded by 2026-12-25-sql-connect-removal.md. Do not re-run the importer: it overwrites live Firestore data.']]);
console.log('ok');"
```
Expected: `ok`.

- [ ] **Step 4: Verify**

```bash
rg -n -i "dataconnect|firebase_data_connect|DefaultConnector" lib test integration_test tools pubspec.yaml firebase.json -g '!node_modules'
flutter analyze --no-fatal-infos
flutter test
```
Expected: no `rg` matches; no analyzer errors; all tests pass.
Comments saying "Data Connect" with a space in `collections.dart` and `master_tables_page.dart` are harmless and stay.

- [ ] **Step 5: Commit**

```bash
git add firebase.json README.md lib/core/constants/app_constants.dart docs/superpowers/plans/2026-11-23-cutover-checklist.md
git commit -m "chore: remove SQL Connect and Cloud SQL leftovers"
```
Do not push until the owner asks.

## Done when

- `firebase.json` has no `dataconnect` key and all tests pass.
- Both SQL instances and both SQL Connect services are gone.
- The billing report shows no new Cloud SQL charges.
