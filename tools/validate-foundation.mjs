import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const requiredTables = `profiles homes home_members rooms assets asset_identifiers
asset_metadata documents document_links warranties maintenance_plans maintenance_events
maintenance_tasks health_score_snapshots health_score_components expenses alerts notifications
recall_sources recall_notices recall_matches inspection_reports inspection_items inspection_media
emergency_information temporary_access_grants device_tokens audit_events feature_flags
support_access_grants`.split(/\s+/);
const requiredFeatures = `auth homes rooms assets documents warranties maintenance health_score
inspections rental_mode emergency alerts expenses reports sharing settings`.split(/\s+/);
const expectedPrivateHomeTables = `homes home_members rooms assets asset_identifiers asset_metadata
documents document_links warranties maintenance_plans maintenance_events maintenance_tasks
health_score_snapshots health_score_components expenses alerts recall_matches inspection_reports
inspection_items inspection_media emergency_information`.split(/\s+/);

export function parseRequirements(csv) {
  const lines = csv.trim().split(/\r?\n/);
  if (lines.shift() !== 'id,title,design_file,implementation_phase,verification') {
    throw new Error('Requirements CSV header differs from the supported contract');
  }
  return lines.map((line) => {
    const fields = line.split(',');
    if (fields.length !== 5 || fields.some((field) => !field.trim())) {
      throw new Error('Requirements CSV must contain five nonempty unquoted fields');
    }
    const [id, title, designFile, phase, verification] = fields;
    return { id: Number(id), title, designFile, phase, verification };
  });
}

/** Phases whose schema and code are delivered and verified in this repository. */
export const deliveredPhases = [0, 1, 2, 3];
const deliveredSchemaPhases = new Set(['2', '3', '4', '5', '6']);
// Reviewed vertical slices may ship without claiming their entire phase.
// Explicit names AND phases keep this from permitting future tables wholesale.
// Phase 7 JSON exports are delivered; PDF generation remains a separate slice.
const deliveredSlices = new Map([['inspection_reports', '7'], ['inspection_items', '7'], ['inspection_media', '7'], ['export_jobs', '7'], ['client_error_reports', '11']]);

/**
 * Keeps the published schema and the design classification in step, in both
 * directions: a table the migrations create must be classified and belong to the
 * delivered phase, and a table classified as delivered must actually exist.
 * Publishing future tables early is what this repository refuses to do.
 */
export function validateSchemaDelivery(createdTables, tables) {
  const errors = [];
  const delivered = new Set(
    tables.filter((table) => deliveredSchemaPhases.has(table.phase)
      || deliveredSlices.get(table.name) === table.phase).map((table) => table.name),
  );
  for (const name of createdTables) {
    if (!delivered.has(name)) errors.push(`Migration creates an unclassified or future table: ${name}`);
  }
  for (const name of delivered) {
    if (!createdTables.has(name)) errors.push(`Delivered table is classified but never created: ${name}`);
  }
  return errors;
}

export function validateContracts(foundation, health, requirements) {
  const errors = [];
  const check = (condition, message) => { if (!condition) errors.push(message); };
  check(foundation.status === 'phase_6_schema_complete', 'Unexpected delivery status');
  check(JSON.stringify(foundation.scope) === JSON.stringify(deliveredPhases),
    'Scope must remain the delivered phases 0 through 3');
  // Phases 4 and 5 ship their full schema, but phase 4 still lacks file capture
  // in the app, so neither is claimed as a delivered phase yet.
  check(foundation.contract_version === 'foundation-1', 'Unexpected foundation version');
  const features = new Set(foundation.features);
  check(features.size === requiredFeatures.length && foundation.features.length === features.size
    && requiredFeatures.every((name) => features.has(name)), 'Feature inventory mismatch');
  check(foundation.ownership.authority === 'homes.owner_id', 'Ownership needs one authoritative reference');
  check(foundation.ownership.derived_role === 'OWNER'
    && [...foundation.ownership.member_roles].sort().join(',') === 'ADMIN,MEMBER,VIEWER',
  'OWNER cannot be a duplicated membership role');
  check(foundation.storage.public === false && foundation.storage.client_direct_access === false
    && foundation.storage.download === 'authenticated_broker', 'Private content must use the authenticated broker');
  check(Number.isInteger(foundation.storage.server_signed_url_ttl_seconds)
    && foundation.storage.server_signed_url_ttl_seconds > 0
    && foundation.storage.server_signed_url_ttl_seconds <= 60, 'Internal signed URL TTL exceeds the design budget');
  const tables = new Map();
  for (const table of foundation.tables) {
    check(!tables.has(table.name), `Duplicate table: ${table.name}`);
    tables.set(table.name, table);
    check(table.rls === true, `Missing RLS intent: ${table.name}`);
    check(['home', 'self', 'self_and_home', 'server', 'catalog'].includes(table.scope), `Unclassified table: ${table.name}`);
    check(/^(?:[2-9]|10|11|later)$/.test(table.phase), `Invalid implementation phase: ${table.name}`);
  }
  for (const name of requiredTables) check(tables.has(name), `Required table missing: ${name}`);
  for (const name of expectedPrivateHomeTables) {
    check(tables.get(name)?.scope === 'home', `Home boundary lost: ${name}`);
  }
  for (const name of ['health_score_snapshots', 'health_score_components', 'recall_matches']) {
    check(tables.get(name)?.client_write === false, `Server authority missing: ${name}`);
  }
  check(requirements.length === 63, 'Expected 63 requirements');
  const ids = new Set(requirements.map((row) => row.id));
  check(ids.size === 63 && Array.from({ length: 63 }, (_, i) => i + 1).every((id) => ids.has(id)),
    'Requirements must cover IDs 1 through 63 exactly once');
  check(requirements.every((row) => /^(?:[1-9]|10|11|later)$/.test(row.phase)), 'Invalid requirement phase');
  check(health.version === foundation.rules.health && health.version === 'HHS-1', 'Health formula version mismatch');
  check(health.status === 'design_arithmetic_only', 'Golden vectors are not runtime health tests');
  check(health.rounding === 'half_up', 'Health rounding must be explicit');
  check(health.minimum_applicable_weight === 60, 'Coverage threshold changed without version review');
  check(health.components.length === 6 && new Set(health.components.map((c) => c.code)).size === 6,
    'Expected six distinct health components');
  check(health.components.every((c) => Number.isInteger(c.weight) && c.weight > 0)
    && health.components.reduce((sum, c) => sum + c.weight, 0) === 100, 'Weights must be positive integers summing to 100');
  check(new Set(health.vectors.map((v) => v.name)).size === health.vectors.length, 'Duplicate health vector names');
  check(['empty', 'explained_87', 'all_zero', 'half_rounds_up', 'below_coverage_threshold'].every(
    (name) => health.vectors.some((v) => v.name === name)), 'Required boundary vectors missing');
  for (const vector of health.vectors) {
    const valid = vector.values.length === health.components.length
      && vector.values.every((v) => v === null || (Number.isInteger(v) && v >= 0 && v <= 100))
      && Number.isInteger(vector.active_assets) && vector.active_assets >= 0;
    check(valid, `Invalid vector inputs: ${vector.name}`);
    if (!valid) continue;
    let weighted = 0n;
    let applicable = 0n;
    vector.values.forEach((value, i) => {
      if (value !== null) {
        const weight = BigInt(health.components[i].weight);
        weighted += BigInt(value) * weight;
        applicable += weight;
      }
    });
    // Integer rational rounding keeps this design checker independent of floating-point behavior.
    const result = vector.active_assets === 0 || applicable < BigInt(health.minimum_applicable_weight)
      ? null : Number((2n * weighted + applicable) / (2n * applicable));
    check(result === vector.expected, `Arithmetic mismatch: ${vector.name}; expected ${vector.expected}, calculated ${result}`);
    check(Number(applicable) === vector.applicable_weight, `Coverage mismatch: ${vector.name}`);
  }
  return errors;
}

const ignoredDirs = new Set(['.git', 'node_modules', '.dart_tool', 'build', 'local-data']);
export function repositoryFiles(directory = root) {
  return fs.readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    if (entry.isSymbolicLink()) return [];
    const full = path.join(directory, entry.name);
    if (entry.isDirectory()) return ignoredDirs.has(entry.name) ? [] : repositoryFiles(full);
    return [full];
  });
}

export function inspectRepository(directory = root) {
  const read = (name) => fs.readFileSync(path.join(directory, name), 'utf8');
  const foundation = JSON.parse(read('contracts/foundation.json'));
  const health = JSON.parse(read('contracts/health-score-v1.json'));
  const requirements = parseRequirements(read('docs/REQUIREMENTS.csv'));
  const errors = validateContracts(foundation, health, requirements);
  const migrations = path.join(directory, 'supabase/migrations');
  const createdTables = new Set();
  for (const name of fs.readdirSync(migrations).sort()) {
    const sql = fs.readFileSync(path.join(migrations, name), 'utf8');
    for (const match of sql.matchAll(/create table (?:if not exists )?(?:public|private)\.([a-z_]+)/g)) {
      createdTables.add(match[1]);
    }
  }
  errors.push(...validateSchemaDelivery(createdTables, foundation.tables));
  const files = repositoryFiles(directory);
  const relative = (file) => path.relative(directory, file).split(path.sep).join('/');
  const documentedTables = new Set([...read('DATABASE.md').matchAll(/^\| ([a-z_]+) \/ /gm)].map((m) => m[1]));
  for (const table of foundation.tables) {
    if (!documentedTables.has(table.name)) errors.push(`Table missing from DATABASE dictionary: ${table.name}`);
  }
  for (const name of documentedTables) {
    if (!foundation.tables.some((t) => t.name === name)) errors.push(`Dictionary table not classified: ${name}`);
  }
  for (const row of requirements) {
    if (!fs.existsSync(path.join(directory, row.designFile))) errors.push(`Requirement ${row.id} has a missing design file`);
  }
  let links = 0;
  for (const file of files) {
    if (!/\.(?:md|json|csv|mjs|ya?ml)$/.test(file) && !['.gitignore', '.gitattributes'].includes(path.basename(file))) continue;
    const content = fs.readFileSync(file, 'utf8');
    const label = relative(file);
    if (/\r/.test(content) || /[\t ]+$/m.test(content) || !content.endsWith('\n')) errors.push(`Formatting issue: ${label}`);
    if (/\uFFFD/.test(content)) errors.push(`Invalid replacement character: ${label}`);
    if (/\.(?:md)$/.test(file)) {
      for (const match of content.matchAll(/\]\(([^\s)]+)\)/g)) {
        const target = match[1];
        if (/^(?:https?:|mailto:|#)/.test(target)) continue;
        links++;
        const resolved = path.resolve(path.dirname(file), decodeURIComponent(target.split('#')[0]));
        const rel = path.relative(directory, resolved);
        if (rel.startsWith(`..${path.sep}`) || path.isAbsolute(rel) || !fs.existsSync(resolved)) {
          errors.push(`Broken or out-of-repository link in ${label}: ${target}`);
        }
      }
    }
    // Small canary scan only; a dedicated scanner and history scan remain release gates.
    const secretPatterns = [
      /-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/,
      /\bgh[pousr]_[A-Za-z0-9]{30,}\b/,
      /\bsb_secret_[A-Za-z0-9_-]{20,}\b/,
      /\bAKIA[0-9A-Z]{16}\b/,
      /\beyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\b/,
    ];
    if (secretPatterns.some((pattern) => pattern.test(content))) errors.push(`Possible credential pattern in ${label}`);
  }
  return { errors, files: files.length, links, requirements: requirements.length, tables: foundation.tables.length, createdTables: createdTables.size, vectors: health.vectors.length };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const result = inspectRepository();
    if (result.errors.length) {
      result.errors.forEach((error) => console.error(`FAIL: ${error}`));
      process.exitCode = 1;
    } else {
      console.log(`PASS: ${result.requirements} requirement mappings; ${result.tables} table classifications; ${result.createdTables} tables created by migrations; ${result.vectors} arithmetic vectors; ${result.links} local links; ${result.files} files checked.`);
      console.log('Scope: design consistency and schema/design agreement only. Behaviour is proven by node --test tools/database.test.mjs and by the Flutter suite, not here. No security certification or restore test is implied.');
    }
  } catch (error) {
    console.error(`FAIL: ${error.message}`);
    process.exitCode = 1;
  }
}
