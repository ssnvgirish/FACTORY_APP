const { test, before, after } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');

// Rules under test. Run with:
//   firebase emulators:exec --only firestore --project rules-test \
//     "node --test tools/firestore-rules-test/rules.test.js"
//
// Identity note: the app stores a user's phone number in users/{authUid}.uid
// and reports reference it via createdBy/operatorId. The auth contexts below
// therefore use internal ids (op1, admin1, ...) that differ from the app-level
// identity (+911, +999, ...) on purpose — this is what catches accidental use
// of request.auth.uid in ownership rules.

let env;

const USERS = {
  // docId: { uid (app identity), roles, isActive, assignedMachines }
  admin1: { uid: '+999', roles: ['admin'], isActive: true, assignedMachines: [] },
  manager1: { uid: '+998', roles: ['plant_manager'], isActive: true, assignedMachines: [] },
  frameSenior1: { uid: '+997', roles: ['frames_senior_operator'], isActive: true, assignedMachines: [] },
  sheetSenior1: { uid: '+996', roles: ['sheet_senior_operator'], isActive: true, assignedMachines: [] },
  supervisor1: { uid: '+995', roles: ['quality_packing_supervisor'], isActive: true, assignedMachines: [] },
  op1: { uid: '+911', roles: ['machine_operator'], isActive: true, assignedMachines: ['Frame Machine 1'] },
  op2: { uid: '+912', roles: ['machine_operator'], isActive: true, assignedMachines: ['Sheet Machine 3'] },
  inactive1: { uid: '+913', roles: ['machine_operator'], isActive: false, assignedMachines: ['Frame Machine 1'] },
  norole1: { uid: '+914', roles: [], isActive: true, assignedMachines: [] },
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'rules-test',
    firestore: {
      rules: fs.readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8'),
    },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [docId, user] of Object.entries(USERS)) {
      await db.doc(`users/${docId}`).set({
        ...user,
        name: docId,
        phone: user.uid,
        fixedSalary: 10000,
      });
    }
  });
});

after(async () => env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

const cleaning = (overrides = {}) => ({
  date: '2026-11-29',
  machineNumber: 'Frame Machine 1',
  machineCondition: 8,
  groundCondition: 8,
  mouldCondition: 8,
  totalScore: 24,
  percentage: 80,
  createdBy: '+911',
  submittedAt: new Date(),
  ...overrides,
});

const sheetCleaning = (overrides = {}) => ({
  date: '2026-11-29',
  machineNumber: 'Sheet Machine 3',
  machineCondition: 8,
  groundCondition: 8,
  mouldCondition: 8,
  totalScore: 24,
  percentage: 80,
  createdBy: '+912',
  submittedAt: new Date(),
  ...overrides,
});

const packing = (overrides = {}) => ({
  date: '2026-11-29',
  machineNumber: 'Frame Machine 2',
  shift: 'Day Shift',
  createdBy: '+995',
  submittedAt: new Date(),
  lineItems: [],
  ...overrides,
});

const productionDetails = (overrides = {}) => ({
  date: '2026-11-29',
  machineNumber: 'Frame Machine 1',
  shift: 'Day Shift',
  createdBy: '+911',
  submittedAt: new Date(),
  totalWeight: 100,
  ...overrides,
});

const writingEfficiency = (overrides = {}) => ({
  date: '2026-11-29',
  machineNumber: 'Frame Machine 1',
  shift: 'Day Shift',
  operatorId: '+911',
  score: 5,
  submittedAt: new Date(),
  ...overrides,
});

// ── Anonymous ───────────────────────────────────────────────────────────────

test('anonymous users cannot read or write anything', async () => {
  await assertFails(anon().doc('master_machines/m1').get());
  await assertFails(anon().doc('frame_cleaning_reports/r1').get());
  await assertFails(anon().doc('frame_cleaning_reports/r1').set(cleaning()));
});

// ── Machine operators ───────────────────────────────────────────────────────

test('operator can create a production report for an assigned machine', async () => {
  await assertSucceeds(
    as('op1').doc('frame_production_details_reports/ok1').set(productionDetails()),
  );
});

test('operator cannot self-score cleaning or tools reports', async () => {
  await assertFails(
    as('op1').doc('frame_cleaning_reports/self1').set(cleaning()),
  );
  await assertFails(
    as('op1').doc('frame_tools_count_reports/self2').set(cleaning()),
  );
  await assertFails(
    as('op2').doc('sheet_cleaning_reports/self3').set(sheetCleaning()),
  );
});

test('operator cannot create a report for an unassigned machine', async () => {
  await assertFails(
    as('op1').doc('frame_cleaning_reports/bad1').set(
      cleaning({ machineNumber: 'Frame Machine 2' }),
    ),
  );
  await assertFails(
    as('op1').doc('sheet_cleaning_reports/bad2').set(sheetCleaning()),
  );
});

test('operator cannot spoof createdBy', async () => {
  await assertFails(
    as('op1').doc('frame_cleaning_reports/spoof1').set(
      cleaning({ createdBy: '+912' }),
    ),
  );
});

test('operator cannot write another user\'s report or a master table', async () => {
  await assertFails(
    as('op2').doc('frame_cleaning_reports/ok1').update({ percentage: 100 }),
  );
  await assertFails(
    as('op1').doc('master_machines/m2').set({ name: 'Frame Machine 9' }),
  );
});

test('operator can delete own production details inside the edit window', async () => {
  const ref = as('op1').doc('frame_production_details_reports/pd-now');
  await assertSucceeds(ref.set(productionDetails()));
  await assertSucceeds(ref.delete());
});

test('operator cannot delete own production details after the edit window', async () => {
  const old = new Date(Date.now() - 2 * 60 * 60 * 1000);
  const ref = as('op1').doc('frame_production_details_reports/pd-old');
  await assertSucceeds(ref.set(productionDetails({ submittedAt: old })));
  await assertFails(ref.delete());
});

test('operator cannot delete a supervisor\'s report', async () => {
  const ref = as('supervisor1').doc('frame_shift_packing_reports/pk1');
  await assertSucceeds(ref.set(packing()));
  await assertFails(as('op1').doc('frame_shift_packing_reports/pk1').delete());
});

test('writing efficiency must be created for the caller, not another operator', async () => {
  await assertSucceeds(
    as('op1').doc('frame_writing_efficiencies/we1').set(writingEfficiency()),
  );
  await assertFails(
    as('op1').doc('frame_writing_efficiencies/we2').set(
      writingEfficiency({ operatorId: '+912' }),
    ),
  );
});

// ── Senior operators ────────────────────────────────────────────────────────

test('frame senior can write frame reports for any frame machine', async () => {
  await assertSucceeds(
    as('frameSenior1').doc('frame_cleaning_reports/fs1').set(
      cleaning({ machineNumber: 'Frame Machine 2', createdBy: '+997' }),
    ),
  );
});

test('frame senior cannot write sheet reports', async () => {
  await assertFails(
    as('frameSenior1').doc('sheet_cleaning_reports/fs2').set(
      sheetCleaning({ createdBy: '+997' }),
    ),
  );
});

test('sheet senior can write sheet reports and moderate them', async () => {
  const ref = as('sheetSenior1').doc('sheet_cleaning_reports/ss1');
  await assertSucceeds(
    ref.set(sheetCleaning({ createdBy: '+996' })),
  );
  await assertSucceeds(ref.update({ percentage: 81 }));
  await assertSucceeds(ref.delete());
});

// ── Packing supervisor ──────────────────────────────────────────────────────

test('supervisor can write packing reports but not cleaning reports', async () => {
  await assertSucceeds(
    as('supervisor1').doc('frame_shift_packing_reports/sup1').set(packing()),
  );
  await assertFails(
    as('supervisor1').doc('frame_cleaning_reports/sup2').set(
      cleaning({ createdBy: '+995' }),
    ),
  );
});

// ── Managers / admins ───────────────────────────────────────────────────────

test('plant manager can moderate any report and write salary', async () => {
  const ref = as('frameSenior1').doc('frame_cleaning_reports/mgr1');
  await assertSucceeds(ref.set(cleaning({ createdBy: '+997' })));
  await assertSucceeds(as('manager1').doc('frame_cleaning_reports/mgr1').delete());

  await assertSucceeds(
    as('manager1').doc('salary_calculations/2026-11-op1').set({
      operatorId: '+911',
      year: 2026,
      month: 11,
      multiplier: 0.9,
    }),
  );
});

test('operator cannot write salary records', async () => {
  await assertFails(
    as('op1').doc('salary_calculations/2026-11-op2').set({
      operatorId: '+911',
      year: 2026,
      month: 11,
      multiplier: 10,
    }),
  );
});

test('admin can write master tables and manage users', async () => {
  await assertSucceeds(
    as('admin1').doc('master_machines/m3').set({ name: 'Frame Machine 3' }),
  );
  await assertSucceeds(
    as('admin1').doc('users/newuser').set({
      uid: '+900',
      name: 'New User',
      roles: ['machine_operator'],
      isActive: true,
    }),
  );
  // Use a throwaway profile: mutating a shared fixture would leak into the
  // tests that run after this one.
  await assertSucceeds(
    as('admin1').doc('users/newuser').update({ isActive: false }),
  );
});

test('operator cannot escalate their own roles or create users', async () => {
  await assertFails(
    as('op1').doc('users/op1').update({ roles: ['admin'] }),
  );
  await assertFails(
    as('op1').doc('users/evil').set({
      uid: '+915',
      name: 'Evil',
      roles: ['admin'],
      isActive: true,
    }),
  );
});

// ── Deactivation, unknown collections, reads ────────────────────────────────

test('deactivated users cannot read reports or write, but can read their own profile', async () => {
  await assertFails(as('inactive1').doc('frame_cleaning_reports/ok1').get());
  await assertFails(
    as('inactive1').doc('frame_cleaning_reports/inactive1').set(
      cleaning({ createdBy: '+913' }),
    ),
  );
  await assertSucceeds(as('inactive1').doc('users/inactive1').get());
});

test('user without a role can read reports but not write any', async () => {
  await assertSucceeds(as('norole1').doc('frame_cleaning_reports/ok1').get());
  await assertFails(
    as('norole1').doc('frame_cleaning_reports/norole1').set(
      cleaning({ createdBy: '+914' }),
    ),
  );
});

test('unknown collections are denied even for admins', async () => {
  await assertFails(
    as('admin1').doc('mystery_collection/x').set({ a: 1 }),
  );
});

test('report documents require a well-formed date and machine number', async () => {
  await assertFails(
    as('op1').doc('frame_cleaning_reports/baddate').set(
      cleaning({ date: '29-11-2026' }),
    ),
  );
  await assertFails(
    as('op1').doc('frame_cleaning_reports/badmachine').set(
      cleaning({ machineNumber: '' }),
    ),
  );
});

// ── Write shapes the app actually produces ─────────────────────────────────

test('rejection reports: frames store both dates, sheets only the production date', async () => {
  await assertSucceeds(
    as('op1').doc('frame_customer_rejection_reports/rej1').set({
      originalProductionDate: '2026-11-20',
      rejectionDate: '2026-11-25',
      machineNumber: 'Frame Machine 1',
      shift: 'Day Shift',
      totalRejectedWeight: 12,
      createdBy: '+911',
      rejectedItems: [],
    }),
  );
  await assertSucceeds(
    as('op2').doc('sheet_customer_rejection_reports/rej2').set({
      originalProductionDate: '2026-11-20',
      machineNumber: 'Sheet Machine 3',
      shift: 'Day Shift',
      totalRejectedRunningFeet: 12,
      createdBy: '+912',
      rejectedItems: [],
    }),
  );
});

test('production submit batch (report + stock counters) succeeds for the owner', async () => {
  const db = as('op1');
  const batch = db.batch();
  batch.set(
    db.doc('frame_production_details_reports/pd-batch'),
    productionDetails(),
  );
  batch.set(
    db.doc('stock_totals/frame'),
    { totalProduced: 100, totalPacked: 0, totalRejected: 0 },
    { merge: true },
  );
  batch.set(
    db.doc('stock_variants/frame__3x2__0_8__Brown'),
    {
      kind: 'frame',
      variant: '3x2',
      density: '0.8',
      color: 'Brown',
      produced: 10,
      packed: 0,
      rejected: 0,
    },
    { merge: true },
  );
  await assertSucceeds(batch.commit());
});

test('stock counters reject unrelated document shapes', async () => {
  await assertFails(
    as('op1').doc('stock_totals/frame').set({ hacked: true }),
  );
  await assertFails(
    as('op1').doc('stock_variants/v1').set({ hacked: true }),
  );
});

test('inactive users cannot write stock counters either', async () => {
  await assertFails(
    as('inactive1').doc('stock_totals/frame').set(
      { totalProduced: 1, totalPacked: 0, totalRejected: 0 },
      { merge: true },
    ),
  );
});

// ── Derived-report edit window (production edit deletes weight + efficiency) ─

test('operator can delete own derived reports inside the edit window', async () => {
  const db = as('op1');
  await assertSucceeds(db.doc('frame_production_weight_reports/derived-w-win').set({
    date: '2026-11-29',
    machineNumber: 'Frame Machine 1',
    shift: 'Day Shift',
    createdBy: '+911',
    efficiencyPercentage: 95,
    submittedAt: new Date(),
  }));
  await assertSucceeds(db.doc('frame_writing_efficiencies/derived-we-win').set({
    date: '2026-11-29',
    machineNumber: 'Frame Machine 1',
    shift: 'Day Shift',
    operatorId: '+911',
    score: 5,
    submittedAt: new Date(),
  }));
  await assertSucceeds(db.doc('frame_production_weight_reports/derived-w-win').delete());
  await assertSucceeds(db.doc('frame_writing_efficiencies/derived-we-win').delete());
});

test('operator cannot delete derived reports after the edit window', async () => {
  const old = new Date(Date.now() - 2 * 60 * 60 * 1000);
  const db = as('op1');
  await assertSucceeds(db.doc('frame_production_weight_reports/derived-w-late').set({
    date: '2026-11-29',
    machineNumber: 'Frame Machine 1',
    shift: 'Day Shift',
    createdBy: '+911',
    efficiencyPercentage: 95,
    submittedAt: old,
  }));
  await assertSucceeds(db.doc('frame_writing_efficiencies/derived-we-late').set({
    date: '2026-11-29',
    machineNumber: 'Frame Machine 1',
    shift: 'Day Shift',
    operatorId: '+911',
    score: 5,
    submittedAt: old,
  }));
  await assertFails(db.doc('frame_production_weight_reports/derived-w-late').delete());
  await assertFails(db.doc('frame_writing_efficiencies/derived-we-late').delete());
});

// ── Production-details edit-window update (deterministic-id overwrite) ─────

test('operator can update own production details inside the edit window', async () => {
  const db = as('op1');
  const ref = db.doc('frame_production_details_reports/pd-upd');
  await assertSucceeds(ref.set(productionDetails()));
  await assertSucceeds(ref.update({ totalWeight: 120 }));
});

test('operator cannot update production details after the edit window', async () => {
  const db = as('op1');
  const old = new Date(Date.now() - 2 * 60 * 60 * 1000);
  const ref = db.doc('frame_production_details_reports/pd-upd-old');
  await assertSucceeds(ref.set(productionDetails({ submittedAt: old })));
  await assertFails(ref.update({ totalWeight: 120 }));
});

// ── Hardened invariants ────────────────────────────────────────────────────

test('future submittedAt cannot extend the edit window', async () => {
  const future = new Date('2099-01-01T00:00:00Z');
  await assertFails(
    as('op1').doc('frame_production_details_reports/pd-future').set(
      productionDetails({ submittedAt: future }),
    ),
  );
});

test('operator cannot mutate createdBy or machineNumber on update', async () => {
  const db = as('op1');
  const ref = db.doc('frame_production_details_reports/pd-immut');
  await assertSucceeds(ref.set(productionDetails()));
  await assertFails(ref.update({ createdBy: '+912' }));
  await assertFails(ref.update({ machineNumber: 'Frame Machine 2' }));
});

test('out-of-bounds efficiency and writing scores are rejected', async () => {
  await assertFails(
    as('op1').doc('frame_production_weight_reports/bad-eff').set({
      date: '2026-11-29',
      machineNumber: 'Frame Machine 1',
      shift: 'Day Shift',
      createdBy: '+911',
      efficiencyPercentage: 1000,
      submittedAt: new Date(),
    }),
  );
  await assertFails(
    as('op1').doc('frame_writing_efficiencies/bad-score').set(
      writingEfficiency({ score: 100 }),
    ),
  );
});

test('operator can delete a nonexistent derived weight doc when deleting own report', async () => {
  const db = as('op1');
  await assertSucceeds(
    db.doc('frame_production_weight_reports/does-not-exist').delete(),
  );
});

test('operator can read own salary but not another operator\'s salary', async () => {
  await assertSucceeds(
    as('manager1').doc('salary_calculations/s-op1').set({ operatorId: '+911', totalSalary: 20000 }),
  );
  await assertSucceeds(
    as('manager1').doc('salary_calculations/s-op2').set({ operatorId: '+912', totalSalary: 25000 }),
  );
  await assertSucceeds(as('op1').doc('salary_calculations/s-op1').get());
  await assertFails(as('op1').doc('salary_calculations/s-op2').get());
});

test('active user with no role cannot overwrite stock counters', async () => {
  await assertFails(
    as('norole1').doc('stock_totals/frame').set(
      { totalProduced: 0, totalPacked: 0, totalRejected: 0 },
      { merge: true },
    ),
  );
});
