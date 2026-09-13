import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { root, parseRequirements, validateContracts, validateSchemaDelivery } from './validate-foundation.mjs';

function fixture() {
  const read = (name) => fs.readFileSync(path.join(root, name), 'utf8');
  return [JSON.parse(read('contracts/foundation.json')), JSON.parse(read('contracts/health-score-v1.json')),
    parseRequirements(read('docs/REQUIREMENTS.csv'))];
}

test('published design contracts are consistent', () => {
  assert.deepEqual(validateContracts(...fixture()), []);
});

const mutations = [
  ['missing requirement', ([, , rows]) => rows.pop(), /63 requirements/],
  ['duplicate requirement ID', ([, , rows]) => { rows[62].id = 1; }, /exactly once/],
  ['missing RLS intent', ([f]) => { f.tables.find((t) => t.name === 'assets').rls = false; }, /Missing RLS intent: assets/],
  ['catalog exposes identifiers', ([f]) => { f.tables.find((t) => t.name === 'asset_identifiers').scope = 'catalog'; }, /Home boundary lost/],
  ['public document access', ([f]) => { f.storage.public = true; }, /Private content/],
  ['client bypasses broker', ([f]) => { f.storage.client_direct_access = true; }, /Private content/],
  ['client can forge score', ([f]) => { f.tables.find((t) => t.name === 'health_score_snapshots').client_write = true; }, /Server authority/],
  ['duplicated owner authority', ([f]) => f.ownership.member_roles.push('OWNER'), /duplicated membership/],
  ['incomplete schema inventory', ([f]) => { f.tables = f.tables.filter((t) => t.name !== 'documents'); }, /Required table missing: documents/],
  ['wrong arithmetic expected', ([, h]) => { h.vectors.find((v) => v.name === 'explained_87').expected = 100; }, /Arithmetic mismatch/],
  ['silent formula version change', ([, h]) => { h.version = 'HHS-2'; }, /version mismatch/],
  ['invalid score input', ([, h]) => { h.vectors[0].values[0] = 101; }, /Invalid vector inputs/],
  ['empty data falsely perfect', ([, h]) => { h.vectors[0].expected = 100; }, /Arithmetic mismatch: empty/],
  ['scope claims an undelivered phase', ([f]) => f.scope.push(3), /Scope must remain/],
  ['delivery status overstates the work', ([f]) => { f.status = 'production_ready'; }, /delivery status/],
];
for (const [name, mutate, expectedError] of mutations) {
  test(`rejects ${name}`, () => {
    const data = fixture();
    mutate(data);
    assert.ok(validateContracts(...data).some((error) => expectedError.test(error)));
  });
}

test('schema delivery accepts exactly the delivered classification', () => {
  const delivered = [
    { name: 'homes', phase: '2' },
    { name: 'rooms', phase: '3' },
    { name: 'extraction_candidates', phase: '8' },
  ];
  assert.deepEqual(validateSchemaDelivery(new Set(['homes', 'rooms']), delivered), []);
});

test('schema delivery rejects a table the design never classified', () => {
  const errors = validateSchemaDelivery(new Set(['homes', 'secret_side_table']), [
    { name: 'homes', phase: '2' },
  ]);
  assert.ok(errors.some((error) => /unclassified or future table: secret_side_table/.test(error)));
});

test('schema delivery rejects publishing a future phase early', () => {
  const errors = validateSchemaDelivery(new Set(['homes', 'extraction_candidates']), [
    { name: 'homes', phase: '2' },
    { name: 'extraction_candidates', phase: '8' },
  ]);
  assert.ok(errors.some((error) => /unclassified or future table: extraction_candidates/.test(error)));
});

test('schema delivery rejects a delivered table that was never created', () => {
  const errors = validateSchemaDelivery(new Set(['homes']), [
    { name: 'homes', phase: '2' },
    { name: 'home_members', phase: '2' },
  ]);
  assert.ok(errors.some((error) => /never created: home_members/.test(error)));
});

test('CSV refuses malformed or empty mappings', () => {
  assert.throws(() => parseRequirements('id,title,design_file,implementation_phase,verification\n1,,README.md,1,DOCS'), /nonempty/);
});

test('document control plane permits its exact schema without claiming future features', () => {
  const tables = [{name:'warranties',phase:'4'},{name:'documents',phase:'4'},{name:'extraction_candidates',phase:'8'}];
  assert.deepEqual(validateSchemaDelivery(new Set(['warranties','documents']),tables),[]);
  assert.ok(validateSchemaDelivery(new Set(),tables).some(e => /never created: warranties/.test(e)));
  assert.ok(validateSchemaDelivery(new Set(['warranties','documents','extraction_candidates']),tables).some(e => /future table: extraction_candidates/.test(e)));
});

test('a delivered table cannot be reassigned to an undelivered phase', () => {
  // Phases 2 through 6 are delivered; moving a shipped table to 7 must fail
  // rather than quietly excuse a table nobody reviewed for that phase.
  assert.ok(validateSchemaDelivery(new Set(['warranties']),[{name:'warranties',phase:'7'}])
    .some(e => /future table: warranties/.test(e)));
});

test('phase 6 schema is delivered without claiming phase 7 inspections',()=>{
  const tables=[{name:'alerts',phase:'6'},{name:'emergency_information',phase:'6'},
    {name:'emergency_contacts',phase:'6'},{name:'inspection_media',phase:'7'}];
  const created=new Set(['alerts','emergency_information','emergency_contacts']);
  assert.deepEqual(validateSchemaDelivery(created,tables),[]);
  created.delete('emergency_contacts');
  assert.ok(validateSchemaDelivery(created,tables).some(e=>/never created: emergency_contacts/.test(e)));
  created.add('emergency_contacts');
  created.add('inspection_media');
  assert.ok(validateSchemaDelivery(created,tables).some(e=>/future table: inspection_media/.test(e)));
});

test('phase 7a slice delivers reports and items without claiming photos or exports',()=>{
  const tables=[{name:'inspection_reports',phase:'7'},{name:'inspection_items',phase:'7'},
    {name:'inspection_media',phase:'7'},{name:'export_jobs',phase:'7'}];
  const created=new Set(['inspection_reports','inspection_items']);
  assert.deepEqual(validateSchemaDelivery(created,tables),[]);
  for (const future of ['inspection_media','export_jobs']) {
    const early=new Set([...created,future]);
    assert.ok(validateSchemaDelivery(early,tables).some(e=>e.includes('future table: '+future)));
  }
});
