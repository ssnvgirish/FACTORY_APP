# Android Release: Review, Test and Deployment Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Do the tasks in order. Tasks marked **GATE** need the owner's explicit "yes" in chat.

**Goal:** Get the Firestore version of Prabitha QC (`com.prabitha.qcapp`) onto every factory phone, safely, before SQL is stopped.

**Order across both plans:**

1. This plan, Tasks 1 to 3 (fix, review, test)
2. `2026-12-25-sql-connect-removal.md` Task 1 (secured Firestore rules)
3. This plan, Tasks 4 to 6 (build, internal testing, rollout)
4. `2026-12-25-sql-connect-removal.md` Tasks 2 to 6 (stop, wait, delete, clean up)
5. This plan, Task 7 (review and test again after the cleanup)

## Verified state on 2026-12-25

| Check | Result |
|---|---|
| `flutter test` | 449 pass, after preloading fonts in `test/flutter_test_config.dart` |
| Firestore rules tests | 29 pass |
| `flutter analyze` | 86 notices, all "info"; they still make CI fail |
| Privacy page | Live at https://wudsy.in/privacy-policy.php |
| Release signing | `android/key.properties` and its keystore exist |
| Release build on this Mac | **Fails**: the network's `ssl-forward-proxy` certificate is not trusted by Java, so Gradle cannot download |
| Firebase Android app ID | **Wrong**: `lib/firebase_options.dart` uses the ID of `com.prabitha.factorymanager`, not `com.prabitha.qcapp` |
| Signing fingerprints in Firebase | **None registered**, so App Check cannot verify the app |
| App Check enforcement | Off for Firestore and Authentication, so the two items above do not block users today |
| App version | `1.0.0+1` |

## Global Constraints

- Everything in the Global Constraints of `2026-12-25-sql-connect-removal.md` also applies.
- Never print or commit `android/key.properties`, the keystore, or test account passwords.
- Keep App Check enforcement **off** until Task 6 Step 4. Turning it on early locks everyone out.
- Do not disable certificate checks to get the build working.
- iOS is out of scope. Its bundle ID is `com.factory.factoryApp` and needs its own plan.

---

### Task 1: Fix release blockers

**Files:**
- Modify: `lib/firebase_options.dart`, `firebase.json`, `.github/workflows/ci.yml`, `pubspec.yaml`
- Already changed: `test/flutter_test_config.dart`

- [ ] **Step 1: Ask the owner** for the highest version code shown in Play Console → App bundle explorer. The new code must be higher. The command below uses 2; change `+2` if needed.

- [ ] **Step 2: Apply the edits**

```bash
node -e "
const fs=require('fs');
const OLD='1:59537575004:android:624889ddb774f899586a99',NEW='1:59537575004:android:59741812f3cff817586a99';
const edit=(f,a,b)=>{const s=fs.readFileSync(f,'utf8');if(!s.includes(a))throw Error(f+': not found: '+a);fs.writeFileSync(f,s.split(a).join(b));};
edit('lib/firebase_options.dart',OLD,NEW);
edit('firebase.json',OLD,NEW);
JSON.parse(fs.readFileSync('firebase.json','utf8'));
edit('.github/workflows/ci.yml','run: flutter analyze','run: flutter analyze --no-fatal-infos');
edit('pubspec.yaml','version: 1.0.0+1','version: 1.0.1+2');
console.log('ok');"
```
Expected: `ok`. The API key is the same for both Android apps, so it does not change.

- [ ] **Step 3: Commit**

```bash
git add lib/firebase_options.dart firebase.json .github/workflows/ci.yml pubspec.yaml test/flutter_test_config.dart docs/superpowers/plans/2026-12-25-release-deployment.md
git commit -m "fix: correct Android Firebase app ID and prepare release 1.0.1"
```

`pubspec.lock` and the plugin registrant files have earlier uncommitted changes from a Flutter upgrade. Ask the owner whether to include them; the tests above passed with them present.

---

### Task 2: Code review

- [ ] **Step 1: Review everything since the last SQL version**

```bash
git diff c3d61bd..HEAD --stat -- lib firestore.rules android
git diff c3d61bd..HEAD -- firestore.rules lib/core/data lib/features/auth lib/features/admin/data
```

- [ ] **Step 2: Answer each question with a file and line as evidence**
  - Does every report write that affects stock update the report and stock together?
  - Does deleting or editing a production or packing report reverse the old stock first?
  - Can an operator write a report as another person or for an unassigned machine? (Must be no.)
  - Can anyone except a manager write salary records? (Must be no.)
  - Can a deactivated user still read or write? (Must be no.)
  - Which staff can read other people's phone numbers and fixed salary? The rules currently let **every active user** read all `users` documents. Report this to the owner as a privacy decision.

- [ ] **Step 3: Report findings** as Blocker, Should fix or Minor. Fix blockers, each with a test, before Task 3. Do not fix the others without asking.

---

### Task 3: Automated tests

- [ ] **Step 1: Run everything**

```bash
flutter analyze --no-fatal-infos; echo "analyze exit $?"
flutter test
firebase emulators:exec --only firestore --project demo-factory "node --test tools/firestore-rules-test/rules.test.js"
```
Expected: `analyze exit 0`, `All tests passed!`, and `fail 0`. `PERMISSION_DENIED` lines in the rules output are normal: those tests check that access is refused.

- [ ] **Step 2: Do Task 1 of the SQL removal plan now** (deploy secured rules; it has its own GATE).

---

### Task 4: Build the release

- [ ] **Step 1: Use a network without the company proxy**, such as a phone hotspot, for the first build. Gradle then keeps its downloads. The alternative is asking IT for the proxy's root certificate and importing it into Java's trust store.

- [ ] **Step 2: Build**

```bash
flutter build appbundle --release
```
Expected: `✓ Built build/app/outputs/bundle/release/app-release.aab`.

- [ ] **Step 3: Check it is not debug-signed**

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab | grep -E "Owner|SHA256:"
```
Expected: the owner is **not** `CN=Android Debug`. Keep the SHA256 value for Task 5.

---

### Task 5: Internal testing on Play (GATE)

Internal testing supports up to 100 testers by email, so it can cover all 7 current users. If the app is only for staff, the owner can stay on this track and not publish publicly.

- [ ] **Step 1: Owner uploads the bundle** in Play Console → Testing → Internal testing, and adds staff email addresses.

- [ ] **Step 2: Owner completes the Play forms**
  - App content → Privacy policy: `https://wudsy.in/privacy-policy.php`
  - Data safety: use `docs/play-store/data-safety.md`
  - App access: a dedicated test login. Give it only the `machine_operator` role, but note that it can still read staff phone numbers and salaries until the Task 2 privacy decision is resolved.

- [ ] **Step 3: Register both fingerprints** for `com.prabitha.qcapp`. Copy the "App signing key" SHA-256 from Play Console → App integrity, and use the upload key SHA-256 from Task 4.

```bash
firebase apps:android:sha:create 1:59537575004:android:59741812f3cff817586a99 "<PLAY_APP_SIGNING_SHA256>" --project prabitha-operations
firebase apps:android:sha:create 1:59537575004:android:59741812f3cff817586a99 "<UPLOAD_KEY_SHA256>" --project prabitha-operations
firebase apps:android:sha:list 1:59537575004:android:59741812f3cff817586a99 --project prabitha-operations
```
Expected: both are listed. The owner also links project `prabitha-operations` under Play Console → App integrity → Play Integrity API.

- [ ] **Step 4: Test on two real phones** installed from the Play link, one operator and one admin:

| Test | Pass when |
|---|---|
| Log in with usual phone and password | Home screen opens |
| Wrong password | Clear error, no crash |
| Submit frame, sheet and scrap reports | Each appears in its list |
| Production, then packing | Dashboard stock rises, then falls |
| Delete the test production report | Stock returns to the earlier value |
| Operator opens an unassigned machine | Not offered or refused |
| Admin creates a user, then deactivates them | New user can log in, then cannot |
| Salary page for a frame and a sheet operator | Figures match a hand check |
| Turn off internet, open a list, turn it back on | No crash, data returns |
| Privacy Policy button on login | Page opens |

Delete the test reports afterwards. Any wrong stock or salary figure, failed login or crash is a blocker: fix it, raise the version code and repeat from Task 3.

---

### Task 6: Roll out (GATE)

- [ ] **Step 1: Ask the owner:** "Move all staff to version 1.0.1?" Wait for yes. Release outside shift hours.
- [ ] **Step 2: Install on every phone** from the internal testing link, or promote to Production if the owner wants a public listing (this needs Google's review). Remove any older app, including one under `com.prabitha.factorymanager`. Tick off all 7 users.
- [ ] **Step 3: Watch for a week.** Daily: Firebase → Firestore → Usage (free limits: 50,000 reads, 20,000 writes), and ask staff about failed saves. The app has no crash reporting, so staff reports and Play Console → Android vitals are the only signals.
- [ ] **Step 4: Consider App Check enforcement.** Only when Firebase → App Check shows nearly all requests as verified, ask the owner whether to enforce it for Firestore. Undo by selecting Unenforce.
- [ ] **Step 5: Tag the release**

```bash
git tag v1.0.1
```

**Rollback:** Play cannot install a lower version. Halt the rollout, fix or revert the code, raise the version code and upload again. SQL stays untouched until rollout is complete, but reports saved in Firestore are not copied back to SQL.

Continue with the SQL removal plan from Task 2.

---

### Task 7: Review and test after the SQL cleanup

- [ ] **Step 1: Confirm only leftovers were removed**

```bash
git diff pre-sql-removal..HEAD --stat -- lib test android ios firestore.rules firestore.indexes.json pubspec.yaml
```
Expected: only `lib/core/constants/app_constants.dart` (one comment), plus any changes the owner knowingly made.

- [ ] **Step 2: Repeat Task 3 Step 1.** Same expected results.
- [ ] **Step 3: Confirm the shutdown.** Both instances and services were `not found` in SQL removal Task 5, staff can log in and save a report, and billing shows no new Cloud SQL charges.

No new app release is needed after the cleanup because app behaviour does not change.
