import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';
import {runReminderJob} from '../workers/notifications/reminder_job.mjs';

test('warranty queue tracks date changes and excludes invented expirations',async t=>{
  const {db,as,close}=await startDatabase();t.after(close);
  const rpc=async(name,args,role='authenticated')=>(await as(1,
    `select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) v`,args,role))[0].v;
  const home=await rpc('create_home',['ضمانات','owner',uid(39000)]);
  const asset=await rpc('create_asset',[home,null,'tv','جهاز',uid(39001)]);
  await rpc('save_notification_preferences',['Etc/UTC',true,'00:00','00:00',[7],0]);
  const warranty=(await db.query(`insert into public.warranties(home_id,asset_id,coverage_scope,term_kind,end_date)
    values($1,$2,'ضمان','fixed',current_date+8) returning id`,[home,asset])).rows[0].id;
  for(const term of ['unknown','lifetime']) await db.query(
    'insert into public.warranties(home_id,asset_id,coverage_scope,term_kind) values($1,$2,$3,$3)',[home,asset,term]);
  await rpc('sync_home_notifications',[home],'service_role');
  const first=(await db.query('select event_key from public.notifications')).rows;
  assert.equal(first.length,1);
  await db.query('update public.warranties set end_date=end_date+1 where id=$1',[warranty]);
  await rpc('sync_home_notifications',[home],'service_role');
  assert.deepEqual((await db.query('select state,count(*)::int n from public.notifications group by state order by state')).rows,
    [{state:'cancelled',n:1},{state:'queued',n:1}]);
  await db.query("update public.assets set lifecycle='retired' where id=$1",[asset]);
  await rpc('sync_home_notifications',[home],'service_role');
  assert.equal((await db.query("select count(*)::int n from public.notifications where state='queued'")).rows[0].n,0);
  await db.query('delete from public.warranties where id=$1',[warranty]);
  assert.equal((await db.query('select count(*)::int n from public.notifications')).rows[0].n,0);
});

test('durable notification queue and worker on PostgreSQL',async t=>{
  const {db,as,close}=await startDatabase();t.after(close);
  let seq=31000;
  const key=()=>uid(seq++);
  const rpc=async(user,name,args=[],role='authenticated')=>(await as(user,
    `select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) v`,args,role))[0].v;
  const svc=(name,args=[])=>rpc(1,name,args,'service_role');
  // Select a recipient zone whose 09:00 today has already passed, at any UTC hour.
  const hour=(await db.query("select extract(hour from now() at time zone 'UTC')::int h")).rows[0].h;
  const zone=hour<9?'Pacific/Kiritimati':'Etc/UTC';
  await rpc(1,'save_notification_preferences',[zone,true,'00:00','00:00',[0],0]);
  const fixture=async()=>{
    const home=await rpc(1,'create_home',['منزل الإشعارات','owner',key()]);
    const asset=await rpc(1,'create_asset',[home,null,'tv','اسم خاص لا يرسل',key()]);
    const date=(await db.query('select (now() at time zone $1)::date::text d',[zone])).rows[0].d;
    const task=await rpc(1,'create_manual_task',[home,asset,'تفاصيل خاصة',date,false,key()]);
    return {home,asset,task};
  };
  const state=async id=>(await db.query('select * from public.notifications where id=$1',[id])).rows[0];
  const clear=()=>db.query("update public.notifications set state='cancelled',lease_token=null,leased_until=null where state in ('queued','leased','sending')");

  await t.test('sync is idempotent; worker acceptance is terminal and payload is generic',async()=>{
    const f=await fixture();await svc('sync_home_notifications',[f.home]);
    await svc('sync_home_notifications',[f.home]);
    assert.equal((await db.query('select count(*)::int n from public.notifications where home_id=$1',[f.home])).rows[0].n,1);
    let sent;
    const result=await runReminderJob({lease:()=>svc('lease_notification'),
      begin:(id,lease)=>svc('begin_notification_send',[id,lease]),
      finish:(id,lease,status,provider)=>svc('finish_notification_send',[id,lease,status,provider]),
      send:async message=>{sent=message;return {status:'accepted',providerId:'provider-1'};}});
    assert.equal(result,'accepted');
    assert.equal(sent.body,'لديك تذكير جديد. افتح التطبيق للاطلاع عليه.');
    assert.equal(JSON.stringify(sent).includes('تفاصيل خاصة'),false);
    await svc('sync_home_notifications',[f.home]);
    assert.equal(await svc('lease_notification'),null,'accepted event never reopens');
  });
  await t.test('client and anonymous roles cannot inspect or forge the queue',async()=>{
    const f=(await db.query('select home_id from public.notifications limit 1')).rows[0];
    assert.deepEqual(await rpc(1,'get_notification_status',[f.home_id]),{accepted:1});
    await assert.rejects(rpc(2,'get_notification_status',[f.home_id]),e=>e.code==='42501');
    await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN')",[f.home_id,uid(5)]);
    assert.deepEqual(await rpc(5,'get_notification_status',[f.home_id]),{},'admin cannot read another recipient status');
    for(const role of ['anon','authenticated']) {
      for(const sql of ['select * from public.notifications','select * from public.alerts',
        'select public.lease_notification()',"select public.sync_home_notifications('00000000-0000-4000-8000-000000000001')"])
        await assert.rejects(as(1,sql,[],role),e=>e.code==='42501');
    }
  });
  await t.test('expired pre-send leases are reclaimable but stale tokens cannot send',async()=>{
    const f=await fixture();await svc('sync_home_notifications',[f.home]);
    const first=await svc('lease_notification');
    assert.equal(await svc('lease_notification'),null);
    await db.query("update public.notifications set leased_until=now()-interval '1 second' where id=$1",[first.id]);
    const second=await svc('lease_notification');assert.equal(second.id,first.id);assert.notEqual(second.lease,first.lease);
    assert.equal(await svc('begin_notification_send',[first.id,first.lease]),null);
    await clear();
  });
  await t.test('membership revocation between leasing and sending cancels without provider access',async()=>{
    const f=await fixture();
    await rpc(2,'save_notification_preferences',[zone,true,'00:00','00:00',[0],0]);
    await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'MEMBER')",[f.home,uid(2)]);
    await svc('sync_home_notifications',[f.home]);
    await db.query("update public.notifications set state='cancelled' where home_id=$1 and recipient_id=$2",[f.home,uid(1)]);
    const job=await svc('lease_notification');
    await db.query('delete from public.home_members where home_id=$1 and user_id=$2',[f.home,uid(2)]);
    assert.equal(await svc('begin_notification_send',[job.id,job.lease]),null);
    assert.equal((await state(job.id)).state,'cancelled');
  });
  await t.test('source completion and deletion generation both invalidate leased jobs',async()=>{
    for(const change of ['source','generation','deleting']) {
      const f=await fixture();await svc('sync_home_notifications',[f.home]);const job=await svc('lease_notification');
      if(change==='source') await db.query("update public.maintenance_tasks set status='skipped' where id=$1",[f.task]);
      else if(change==='generation') await db.query('update public.homes set deletion_generation=deletion_generation+1 where id=$1',[f.home]);
      else await db.query("update public.homes set lifecycle='deleting' where id=$1",[f.home]);
      assert.equal(await svc('begin_notification_send',[job.id,job.lease]),null);
      assert.equal((await state(job.id)).state,'cancelled');
    }
  });
  await t.test('known rejection backs off; five attempts end in failure',async()=>{
    const f=await fixture();await svc('sync_home_notifications',[f.home]);
    for(let i=1;i<=5;i++) {
      const job=await svc('lease_notification');assert.ok(job);
      await svc('begin_notification_send',[job.id,job.lease]);
      assert.equal(await svc('finish_notification_send',[job.id,job.lease,'retryable',null]),true);
      const n=await state(job.id);assert.equal(n.attempts,i);
      assert.equal(n.state,i===5?'failed':'queued');
      assert.equal(await svc('lease_notification'),null);
      await db.query("update public.notifications set next_attempt_at=now()-interval '1 second' where id=$1",[job.id]);
    }
  });
  await t.test('lost send acknowledgement becomes uncertain, never an automatic retry',async()=>{
    const f=await fixture();await svc('sync_home_notifications',[f.home]);const job=await svc('lease_notification');
    await svc('begin_notification_send',[job.id,job.lease]);
    await db.query("update public.notifications set leased_until=now()-interval '1 second' where id=$1",[job.id]);
    assert.equal(await svc('lease_notification'),null);
    assert.equal((await state(job.id)).state,'uncertain');
    assert.equal(await svc('finish_notification_send',[job.id,job.lease,'accepted','late-provider']),false);
    await svc('sync_home_notifications',[f.home]);assert.equal(await svc('lease_notification'),null);
  });
  await t.test('cross-home alert references fail even for server writes',async()=>{
    const homes=(await db.query('select id from public.homes order by id limit 2')).rows;
    const n=(await db.query('select id,home_id from public.notifications limit 1')).rows[0];
    const other=homes.find(h=>h.id!==n.home_id);
    await assert.rejects(db.query('update public.notifications set home_id=$1 where id=$2',[other.id,n.id]),e=>e.code==='23503');
  });
  await t.test('new quiet hours defer a leased attempt; disabling cancels it and re-enable cannot resurrect it',async()=>{
    const f=await fixture();await svc('sync_home_notifications',[f.home]);const job=await svc('lease_notification');
    const times=(await db.query("select to_char(now() at time zone $1,'HH24:MI') qs,to_char((now() at time zone $1)+interval '1 hour','HH24:MI') qe",[zone])).rows[0];
    let prefs=await rpc(1,'get_notification_preferences');
    prefs=await rpc(1,'save_notification_preferences',[zone,true,times.qs,times.qe,[0],prefs.revision]);
    assert.equal(await svc('begin_notification_send',[job.id,job.lease]),null);
    assert.equal((await state(job.id)).state,'queued');
    assert.equal((await db.query('select next_attempt_at>now() future from public.notifications where id=$1',[job.id])).rows[0].future,true);
    prefs=await rpc(1,'save_notification_preferences',[zone,false,'00:00','00:00',[0],prefs.revision]);
    await svc('sync_home_notifications',[f.home]);assert.equal((await state(job.id)).state,'cancelled');
    await rpc(1,'save_notification_preferences',[zone,true,'00:00','00:00',[0],prefs.revision]);
    await svc('sync_home_notifications',[f.home]);assert.equal((await state(job.id)).state,'cancelled');
  });
  await t.test('synchronization is not truncated by the 500-row preview limit',async()=>{
    const f=await fixture();
    await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
      select $1,$2,'متابعة '||i,(now() at time zone $3)::date from generate_series(1,505) i`,[f.home,f.asset,zone]);
    assert.equal(await svc('sync_home_notifications',[f.home]),506);
    await svc('sync_home_notifications',[f.home]);
    assert.equal((await db.query('select count(*)::int n from public.notifications where home_id=$1',[f.home])).rows[0].n,506);
    await clear();
  });
});
