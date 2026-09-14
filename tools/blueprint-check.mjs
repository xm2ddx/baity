// Checks docs/BLUEPRINT.md against the code and the migrated database, so the
// document cannot quietly drift. Exits non-zero on any mismatch.
//
//   node tools/blueprint-check.mjs
import { readFileSync, readdirSync, existsSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { startDatabase } from './db-harness.mjs';

// BLUEPRINT_FILE lets a negative control point the check at a deliberately broken copy.
const doc = readFileSync(process.env.BLUEPRINT_FILE ?? 'docs/BLUEPRINT.md', 'utf8');
const problems = [];
const check = (ok, message) => { if (!ok) problems.push(message); };

function walk(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) walk(path, out);
    else if (path.endsWith('.dart')) out.push(path);
  }
  return out;
}
const dart = walk('apps/mobile/lib').map((f) => readFileSync(f, 'utf8')).join('\n');

function section(title) {
  const start = doc.indexOf(`\n### ${title}`);
  if (start < 0) { problems.push(`missing section ${title}`); return ''; }
  const next = doc.indexOf('\n### ', start + 5);
  const nextTop = doc.indexOf('\n## ', start + 5);
  const end = Math.min(...[next, nextTop].filter((i) => i > 0), doc.length);
  return doc.slice(start, end);
}

const { db, close } = await startDatabase({ users: 1 });
try {
  const { rows: functions } = await db.query(`
    select p.proname as name,
           coalesce(array(select regexp_replace(a, '^p_', '') from unnest(p.proargnames[1:p.pronargs]) a), '{}') as args,
           has_function_privilege('authenticated', p.oid, 'execute') as app,
           has_function_privilege('service_role', p.oid, 'execute') as service
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'`);
  const byName = new Map(functions.map((f) => [f.name, f]));
  const { rows: errors } = await db.query(`
    select distinct m[1] as code, m[2] as message
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
    lateral regexp_matches(p.prosrc,
      'errcode\\s*:?=\\s*''([0-9A-Z]{5})''\\s*,\\s*message\\s*:?=\\s*''([a-z_]+)''', 'gi') m
    where n.nspname in ('public', 'private')`);
  const { rows: [{ tables, rls, private_tables }] } = await db.query(`
    select count(*)::int tables, count(*) filter (where c.relrowsecurity)::int rls,
           count(*) filter (where n.nspname = 'private')::int private_tables
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r' and n.nspname in ('public', 'private')`);

  // 8.3 / 8.4: every documented function exists with the same argument names
  // in the same order, in the right audience, and none is left undocumented.
  const documented = new Map();
  for (const [title, audience] of [['8.3 دوال التطبيق (93)', 'app'], ['8.4 دوال الخادم فقط (24)', 'server']]) {
    for (const line of section(title).split('\n')) {
      const m = line.match(/^\| `([a-z_]+)` \| ([^|]*) \|/);
      if (!m) continue;
      const [, name, argText] = m;
      documented.set(name, audience);
      const fn = byName.get(name);
      if (!fn) { problems.push(`documented function does not exist: ${name}`); continue; }
      const args = argText.trim() === '—' ? [] : argText.split(',').map((a) => a.trim().split(/\s+/)[0]);
      check(JSON.stringify(args) === JSON.stringify(fn.args), `${name}: documented args ${args.join(',')} but database has ${fn.args.join(',')}`);
      check(audience === 'app' ? fn.app : (fn.service && !fn.app), `${name}: documented as ${audience} but privileges say app=${fn.app} service=${fn.service}`);
    }
  }
  for (const fn of functions) check(documented.has(fn.name), `undocumented function: ${fn.name}`);
  const appCount = functions.filter((f) => f.app).length;
  const serverCount = functions.filter((f) => !f.app && f.service).length;
  check(appCount === 93 && serverCount === 24 && functions.length === 117, `function counts changed: ${functions.length} total, ${appCount} app, ${serverCount} server`);
  check(tables === 42 && rls === 42 && private_tables === 12, `table counts changed: ${tables} tables, ${rls} with RLS, ${private_tables} private`);

  // 7.3: every documented error exists under that errcode, and all are listed.
  const errorKeys = new Set(errors.map((e) => `${e.code}:${e.message}`));
  const listed = new Set();
  for (const line of section('7.3 أخطاء قاعدة البيانات (78 رمزًا، مولدة من الدوال)').split('\n')) {
    const m = line.match(/^\| `(\d{5}|[0-9A-Z]{5})` \|[^|]*\| (.*) \|$/);
    if (!m) continue;
    for (const [, message] of m[2].matchAll(/`([a-z_]+)`/g)) {
      listed.add(`${m[1]}:${message}`);
      check(errorKeys.has(`${m[1]}:${message}`), `documented error not raised by SQL: ${m[1]} ${message}`);
    }
  }
  for (const key of errorKeys) check(listed.has(key), `undocumented SQL error: ${key}`);
  check(errorKeys.size === 78, `SQL error count changed: ${errorKeys.size}`);
} finally {
  await close();
}

// 7.2: messages are quoted verbatim from lib/core/failure.dart.
const failure = readFileSync('apps/mobile/lib/core/failure.dart', 'utf8').replace(/'\s*\n\s*'/g, '');
for (const line of section('7.2 أخطاء التطبيق ورسائلها (نصوص حرفية من `lib/core/failure.dart`)').split('\n')) {
  const m = line.match(/^\| `([a-zA-Z]+)` \|[^|]*\| (.+) \|$/);
  if (!m || m[1] === 'FailureCode') continue; // the header row names the enum itself
  check(new RegExp(`\\b${m[1]}\\b`).test(failure), `FailureCode missing: ${m[1]}`);
  check(failure.includes(`'${m[2].trim()}'`), `message for ${m[1]} is not verbatim`);
}

// 5.x / 3.1: screens, widgets and ports named in the document exist in the app.
for (const [, name] of doc.matchAll(/\b([A-Z][A-Za-z]+Page)\b/g)) {
  check(new RegExp(`class ${name}\\b`).test(dart), `screen not found: ${name}`);
}
const pages = new Set([...dart.matchAll(/class ([A-Z][A-Za-z]+Page)\b/g)].map((m) => m[1]));
check(pages.size === 32, `screen count changed: ${pages.size}`);
for (const name of ['SectionIntro', 'AppBusy', 'AppEmptyState', 'AppMessage', 'pagePadding', 'HomePorts', 'OfflineLeaseState', 'PushPermission', 'AttentionPriority', 'HealthStatus', 'WarrantyTerm']) {
  check(dart.includes(name), `component or type not found: ${name}`);
}
for (const value of ['insufficientData', 'restarted', 'notDetermined', 'urgent', 'lifetime', 'unsupported', 'notInspected', 'minorDamage']) {
  check(dart.includes(value), `state value not found: ${value}`);
}
const scopeFile = readFileSync('apps/mobile/lib/app/home_scope.dart', 'utf8');
const ports = scopeFile.slice(scopeFile.indexOf('class HomePorts'), scopeFile.indexOf('class HomeScope'));
const required = (ports.match(/required this\.\w+/g) || []).length;
const optional = (ports.match(/^\s+this\.\w+,$/gm) || []).length;
check(required === 13 && optional === 9, `HomePorts changed: ${required} required, ${optional} optional`);

// Paths written in backticks exist.
for (const [, path] of doc.matchAll(/`((?:apps|docs|lib|supabase|tools|workers|\.vscode)\/[A-Za-z0-9_./-]+|[A-Z_]+\.md)`/g)) {
  const candidates = [path, join('apps/mobile', path), join('docs', path)];
  check(candidates.some((p) => existsSync(p)), `path not found: ${path}`);
}
const migrations = readdirSync('supabase/migrations').filter((f) => f.endsWith('.sql')).length;
check(migrations === 35, `migration count changed: ${migrations}`);

// Internal anchors in the table of contents resolve to headings.
const headings = new Set([...doc.matchAll(/^## (.+)$/gm)].map((m) => m[1].trim().toLowerCase().replace(/[^\p{L}\p{N}\s-]/gu, '').replace(/\s+/g, '-')));
for (const [, anchor] of doc.matchAll(/\]\(#([^)]+)\)/g)) check(headings.has(anchor), `broken anchor: #${anchor}`);

if (problems.length) {
  console.log(problems.map((p) => `FAIL ${p}`).join('\n'));
  console.log(`blueprint-check: ${problems.length} problem(s)`);
  process.exit(1);
}
console.log('blueprint-check: PASS (functions, arguments, privileges, errors, messages, screens, states, ports, paths, anchors)');
