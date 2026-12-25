'use strict';
// READ ONLY. Compares every Data Connect row with its Firestore document,
// including embedded children and stock counters. Writes nothing to either side.
// Prints ids and field names only, never values. Passwords are not requested.
//
//   node compare.js     exit 0 = Firestore holds everything SQL holds, 1 = it does not
//
// Documents that exist only in Firestore are expected once the app is in use:
// they are counted but are not a failure.

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { isDeepStrictEqual } = require('node:util');
const { Firestore, Timestamp } = require('@google-cloud/firestore');

const { users, collections } = require('./config');
const { parseSchema, timestampFields } = require('./schema');
const { pluralize, convertDoc, normalizePhone } = require('./transform');
const { buildStock } = require('./stock');
const { firestoreSettings } = require('./credentials');

const PROJECT = 'prabitha-operations';
const PAGE = 500;
const schema = parseSchema(
  fs.readFileSync(path.join(__dirname, '../../dataconnect/schema/schema.gql'), 'utf8'),
);
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'compare-'));

function query(gql) {
  const file = path.join(tmp, 'q.gql');
  fs.writeFileSync(file, gql);
  const out = execFileSync(
    'firebase',
    ['dataconnect:execute', file, '--service', 'prabitha-operations-service',
      '--location', 'asia-south1', '--project', PROJECT, '--no-debug-details'],
    { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, stdio: ['ignore', 'pipe', 'pipe'] },
  );
  const parsed = JSON.parse(out.slice(out.indexOf('{')));
  if (parsed.errors) throw new Error(JSON.stringify(parsed.errors).slice(0, 500));
  return parsed.data;
}

function rowsOf(type, isChild) {
  const root = pluralize(type);
  const fields = ['id', ...schema[type].all.filter((f) => f !== 'password'),
    ...(isChild ? ['report { id }'] : [])].join(' ');
  const rows = [];
  for (let offset = 0; ; offset += PAGE) {
    const page = query(
      `query Compare { ${root}(orderBy: [{ id: ASC }], limit: ${PAGE}, offset: ${offset}) { ${fields} } }`,
    )[root];
    rows.push(...page);
    if (page.length < PAGE) return rows;
  }
}

const convert = (row, type, drop = []) => convertDoc(row, {
  drop,
  timestampFields: timestampFields(schema, type),
  toTimestamp: (d) => Timestamp.fromDate(d),
});

function normalize(v) {
  if (v instanceof Timestamp) return v.toMillis();
  if (Array.isArray(v)) return v.map(normalize);
  if (v && typeof v === 'object') {
    return Object.fromEntries(Object.keys(v).sort().map((k) => [k, normalize(v[k])]));
  }
  return v;
}

function differingFields(a, b) {
  return [...new Set([...Object.keys(a), ...Object.keys(b)])]
    .filter((k) => !isDeepStrictEqual(normalize(a[k]), normalize(b[k])));
}

async function main() {
  const db = new Firestore(firestoreSettings(PROJECT));
  const converted = {};
  let compared = 0;
  let missing = 0;
  let different = 0;
  let firestoreOnly = 0;

  // Users are keyed by Auth uid in Firestore, so match on phone.
  const userDocs = new Map((await db.collection(users.col).get()).docs
    .map((d) => [d.data().phone, d.data()]));
  for (const row of rowsOf(users.type)) {
    compared++;
    const want = convert(row, users.type);
    want.phone = normalizePhone(row.phone);
    want.email = want.email || '';
    want.roles = row.roles || [];
    want.assignedMachines = row.assignedMachines || [];
    const got = userDocs.get(want.phone);
    if (!got) { missing++; console.log(`MISSING users ${row.id}`); continue; }
    const fields = differingFields(want, got);
    if (fields.length) { different++; console.log(`DIFF users ${row.id}: ${fields.join(', ')}`); }
  }

  for (const c of collections) {
    const children = (c.children || []).map((ch) => ({ ...ch, rows: rowsOf(ch.type, true) }));
    const docs = new Map((await db.collection(c.col).get()).docs.map((d) => [d.id, d.data()]));
    converted[c.col] = [];
    const rows = rowsOf(c.type);
    for (const row of rows) {
      compared++;
      const want = convert(row, c.type);
      for (const ch of children) {
        want[ch.key] = ch.rows
          .filter((x) => x.report && x.report.id === row.id)
          .map((x) => convert(x, ch.type, ['report']));
      }
      converted[c.col].push(want);
      const got = docs.get(row.id);
      if (!got) { missing++; console.log(`MISSING ${c.col} ${row.id}`); continue; }
      const fields = differingFields(want, got);
      if (fields.length) { different++; console.log(`DIFF ${c.col} ${row.id}: ${fields.join(', ')}`); }
    }
    const sqlIds = new Set(rows.map((r) => r.id));
    firestoreOnly += [...docs.keys()].filter((id) => !sqlIds.has(id)).length;
  }

  for (const kind of ['frame', 'sheet']) {
    const { totals } = buildStock(kind,
      converted[`${kind}_production_details_reports`],
      converted[`${kind}_shift_packing_reports`]);
    const live = (await db.collection('stock_totals').doc(kind).get()).data() || {};
    const same = Object.keys(totals).every((k) => Math.abs(totals[k] - (live[k] || 0)) < 0.01);
    console.log(`stock ${kind}: ${same ? 'same as SQL' : 'differs from SQL (expected once new reports exist in Firestore)'}`);
  }

  console.log(`\ncompared=${compared} missing=${missing} different=${different} firestoreOnly=${firestoreOnly}`);
  const ok = missing === 0 && different === 0;
  console.log(ok ? 'SAFE: Firestore holds everything SQL holds.' : 'STOP: review the lines above.');
  process.exitCode = ok ? 0 : 1;
}

main()
  .catch((e) => { console.error(e.message); process.exitCode = 1; })
  .finally(() => fs.rmSync(tmp, { recursive: true, force: true }));
