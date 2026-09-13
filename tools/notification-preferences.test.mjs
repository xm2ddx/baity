import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';

test('recipient preferences and reminder-v1 preview', async t=>{
  const {db,as,close}=await startDatabase(); t.after(close);
  const rpc=async(user,name,args=[]) => (await as(user,
    `select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) v`,args))[0].v;
  const save=(user,revision,overrides={})=>rpc(user,'save_notification_preferences',[
    overrides.zone??'Asia/Riyadh',overrides.enabled??true,
    overrides.start??'22:00',overrides.end??'08:00',overrides.thresholds??[90,30,7],revision]);
  const home=await rpc(1,'create_home',['منزل','owner',uid(21000)]);
  const asset=await rpc(1,'create_asset',[home,null,'tv','جهاز',uid(21001)]);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'MEMBER'),($1,$3,'VIEWER')",[home,uid(2),uid(3)]);
  const previewSql=`select * from jsonb_to_recordset(public.preview_home_notifications($1)) as r(
    event_key text,source_kind text,source_id uuid,threshold_days integer,scheduled_at timestamptz,
    recipient_timezone text,scheduled_local text)`;
  const preview=(user=1)=>as(user,previewSql,[home]);
  await t.test('defaults do not create rows; each user sees only their own settings',async()=>{
    assert.equal((await rpc(1,'get_notification_preferences')).revision,0);
    assert.deepEqual(await as(1,'select * from public.notification_preferences'),[]);
    assert.equal((await save(1,0)).revision,1);
    assert.deepEqual(await as(2,'select * from public.notification_preferences'),[]);
    assert.equal((await rpc(2,'get_notification_preferences')).revision,0);
    await assert.rejects(as(1,"update public.notification_preferences set enabled=false"),e=>e.code==='42501');
  });
  await t.test('invalid zones, duplicate/out-of-range thresholds and stale revisions fail atomically',async()=>{
    for(const overrides of [{zone:'Mars/Olympus'},{thresholds:[7,7]},{thresholds:[-1]},
      {thresholds:[366]},{thresholds:[null]},{thresholds:[[7]]},{start:'24:00'},{end:'08:00:01'}]) {
      await assert.rejects(save(1,1,overrides),e=>e.code==='22023');
    }
    await assert.rejects(save(1,0),e=>e.code==='40001');
    assert.equal((await rpc(1,'get_notification_preferences')).revision,1);
    const result=await save(1,1,{thresholds:[7,90,30]});
    assert.deepEqual(result.warranty_thresholds,[90,30,7]);
  });
  await t.test('quiet-hour boundaries, equal endpoints and daytime intervals',async()=>{
    const next=async(at,start,end,zone='Asia/Riyadh')=>(await db.query(
      'select private.after_quiet_hours($1,$2,$3,$4) v',[at,zone,start,end])).rows[0].v.toISOString();
    assert.equal(await next('2026-01-01T19:00:00Z','22:00','08:00'),'2026-01-02T05:00:00.000Z');
    assert.equal(await next('2026-01-01T05:00:00Z','22:00','08:00'),'2026-01-01T05:00:00.000Z');
    assert.equal(await next('2026-01-01T06:00:00Z','08:00','12:00'),'2026-01-01T09:00:00.000Z');
    assert.equal(await next('2026-01-01T06:00:00Z','08:00','08:00'),'2026-01-01T06:00:00.000Z');
    // New York spring gap and autumn overlap: nonexistent 02:30 -> 03:30;
    // ambiguous 01:30 -> later occurrence, never the earlier offset.
    assert.equal(await next('2026-03-08T06:45:00Z','22:00','02:30','America/New_York'),'2026-03-08T07:30:00.000Z');
    assert.equal(await next('2026-11-01T04:30:00Z','22:00','01:30','America/New_York'),'2026-11-01T06:30:00.000Z');
  });
  await t.test('preview has canonical unique keys and defers into recipient quiet-hour end',async()=>{
    await db.query(`insert into public.warranties(home_id,asset_id,coverage_scope,term_kind,end_date)
      values($1,$2,'المحرك','fixed',current_date+100)`,[home,asset]);
    await save(1,2,{start:'08:00',end:'12:00'});
    const rows=await preview();
    assert.equal(rows.length,3);
    assert.equal(new Set(rows.map(r=>r.event_key)).size,3);
    assert.deepEqual(await preview(),rows);
    assert.deepEqual(rows.map(r=>r.threshold_days),[90,30,7]);
    for(const row of rows) assert.equal(row.scheduled_at.getUTCHours(),9,'12:00 Riyadh');
    const keys=rows.map(r=>r.event_key);
    await db.exec("set datestyle='SQL, DMY'");
    try {
      assert.deepEqual((await as(1,"select value->>'event_key' event_key from jsonb_array_elements(public.preview_home_notifications($1))",[home])).map(r=>r.event_key),keys);
    } finally { await db.exec("set datestyle='ISO, MDY'"); }
    await save(1,3,{start:'22:00',end:'08:00'});
    assert.deepEqual((await preview()).map(r=>r.event_key),keys,'clock changes cannot create new event identities');
    assert.notDeepEqual((await preview(2)).map(r=>r.event_key),keys,'recipient is part of identity');
  });
  await t.test('disabled reminders and empty thresholds produce no warranty schedule',async()=>{
    await save(1,4,{enabled:false}); assert.deepEqual(await preview(),[]);
    await save(1,5,{thresholds:[]}); assert.deepEqual(await preview(),[]);
  });
  await t.test('open maintenance remains independent of warranty thresholds and disappears when closed',async()=>{
    await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
      values($1,$2,'تنظيف',current_date+2)`,[home,asset]);
    const rows=await preview();assert.equal(rows.length,1);
    assert.equal(rows[0].source_kind,'maintenance');assert.equal(rows[0].threshold_days,0);
    await db.query("update public.maintenance_tasks set status='skipped' where home_id=$1",[home]);
    assert.deepEqual(await preview(),[]);
  });
  await t.test('anonymous callers cannot reach settings or preview',async()=>{
    for(const sql of ['select public.get_notification_preferences()',
      `select * from public.preview_home_notifications('${home}')`]) {
      await assert.rejects(as(1,sql,[],'anon'),e=>e.code==='42501');
    }
    await assert.rejects(as(1,'insert into public.notification_preferences(user_id) values($1)',[uid(1)]),e=>e.code==='42501');
  });
  await t.test('viewer, outsider and revoked identity cannot preview',async()=>{
    await assert.rejects(preview(3),e=>e.code==='42501');
    await assert.rejects(preview(4),e=>e.code==='42501');
    await db.query('delete from public.home_members where home_id=$1 and user_id=$2',[home,uid(2)]);
    await assert.rejects(preview(2),e=>e.code==='42501');
    await db.query('insert into private.revoked_sessions(session_id,user_id) values($1,$2)',[uid(101),uid(1)]);
    await assert.rejects(rpc(1,'get_notification_preferences'),e=>e.code==='42501');
    await assert.rejects(save(1,6),e=>e.code==='42501');
    assert.deepEqual(await as(1,'select * from public.notification_preferences'),[]);
  });
});
