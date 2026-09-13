import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {once} from 'node:events';
import {spawnSync} from 'node:child_process';
import {startDatabase,uid} from './db-harness.mjs';
import {createReminderPorts} from '../workers/notifications/rpc_ports.mjs';
import {runReminderSweep} from '../workers/notifications/scheduler.mjs';
import {runReminderJob} from '../workers/notifications/reminder_job.mjs';

test('RPC transport and scheduler process all homes against PostgreSQL over local HTTP',async t=>{
  const {db,as,close}=await startDatabase();t.after(close);
  const homeIds=[uid(50000),uid(50001),uid(50002),uid(50003),uid(50004)];
  for(const id of homeIds) await db.query('insert into public.homes(id,owner_id,name) values($1,$2,$3)',[id,uid(1),'منزل']);
  await db.query("update public.homes set lifecycle='deleting' where id=$1",[homeIds[4]]);
  const call=async(name,args,role='service_role')=>(await as(1,
    `select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) value`,args,role))[0].value;
  await t.test('all homes, including deleting ones, use keyset pages restricted to service role',async()=>{
    assert.deepEqual(await call('notification_home_page',[null,2]),homeIds.slice(0,2));
    assert.deepEqual(await call('notification_home_page',[homeIds[1],200]),homeIds.slice(2));
    for(const size of [0,201,null]) await assert.rejects(call('notification_home_page',[null,size]),e=>e.code==='22023');
    for(const role of ['anon','authenticated']) await assert.rejects(call('notification_home_page',[null,2],role),e=>e.code==='42501');
  });
  const specs={notification_home_page:['p_after','p_limit'],sync_home_notifications:['p_home'],
    lease_notification:[],begin_notification_send:['p_id','p_lease'],
    finish_notification_send:['p_id','p_lease','p_result','p_provider_id']};
  const requests=[];
  const server=createServer(async(req,res)=>{
    try {
      const name=req.url.split('/').at(-1);assert.ok(Object.hasOwn(specs,name));
      const chunks=[];for await(const chunk of req) chunks.push(chunk);
      const body=JSON.parse(Buffer.concat(chunks).toString());
      assert.equal(req.headers.apikey,'sb_secret_test');assert.equal(req.headers.authorization,undefined);
      requests.push(name);
      const result=await call(name,specs[name].map(key=>body[key]));
      res.setHeader('Content-Type','application/json');res.end(JSON.stringify(result));
    }catch(_){res.writeHead(500).end('{}');}
  });
  server.listen(0,'127.0.0.1');await once(server,'listening');
  t.after(()=>new Promise(resolve=>{server.close(resolve);server.closeAllConnections();}));
  let sent=0;
  const ports=createReminderPorts({url:`http://127.0.0.1:${server.address().port}`,secretKey:'sb_secret_test',
    send:async()=>{sent++;return {status:'accepted',providerId:'local-test'};}});
  await t.test('bounded sweep resumes without skipping or duplicating a home',async()=>{
    const first=await runReminderSweep(ports,{pageSize:2,maxPages:1});
    assert.equal(first.status,'partial');assert.equal(first.cursor,homeIds[1]);assert.equal(first.homes,2);
    const second=await runReminderSweep(ports,{pageSize:2,after:first.cursor});
    assert.equal(second.status,'complete');assert.equal(second.homes,3);assert.equal(second.cursor,null);
    assert.equal(requests.filter(n=>n==='sync_home_notifications').length,5);assert.equal(sent,0);
  });
  await t.test('same adapter completes an actual queue attempt with a fake provider',async()=>{
    const hour=(await db.query("select extract(hour from now() at time zone 'UTC')::int h")).rows[0].h;
    const zone=hour<9?'Pacific/Kiritimati':'Etc/UTC';
    await call('save_notification_preferences',[zone,true,'00:00','00:00',[0],0],'authenticated');
    const asset=await call('create_asset',[homeIds[0],null,'tv','جهاز',uid(50010)],'authenticated');
    await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
      values($1,$2,'صيانة',(now() at time zone $3)::date)`,[homeIds[0],asset,zone]);
    await ports.syncHome(homeIds[0]);
    assert.equal(await runReminderJob(ports),'accepted');assert.equal(sent,1);
    assert.equal(await runReminderJob(ports),'idle');assert.equal(sent,1);
  });
  await t.test('bounded mobile feeds return one JSON scalar containing more than the API row limit',async()=>{
    const asset=(await db.query('select id from public.assets limit 1')).rows[0].id;
    await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
      select $1,$2,'مهمة '||i,current_date+1 from generate_series(1,250) i`,[homeIds[0],asset]);
    const feed=await as(1,'select public.list_home_attention($1) value',[homeIds[0]]);
    assert.equal(feed.length,1);assert.equal(feed[0].value.length,251);
    const preview=await as(1,'select public.preview_home_notifications($1) value',[homeIds[0]]);
    assert.equal(preview.length,1);assert.ok(preview[0].value.length>=250);
    for(const name of ['list_home_attention','preview_home_notifications']) {
      await assert.rejects(as(1,`select private.${name}($1)`,[homeIds[0]]),e=>e.code==='42501');
      await assert.rejects(as(1,`select public.${name}($1)`,[homeIds[0]],'anon'),e=>e.code==='42501');
    }
  });
  await t.test('deletion of the cursor home between pages cannot skip the next home',async()=>{
    const first=await call('notification_home_page',[null,2]);
    await db.query('delete from public.homes where id=$1',[first[1]]);
    assert.deepEqual(await call('notification_home_page',[first[1],2]),homeIds.slice(2,4));
  });
});

test('one-shot entry point fails closed without configuration and never prints keys',()=>{
  const result=spawnSync(process.execPath,['workers/notifications/sync_once.mjs'],{
    encoding:'utf8',timeout:5000,env:{...process.env,SUPABASE_URL:'not-a-url',SUPABASE_SECRET_KEY:'local-test-key'}});
  assert.equal(result.status,1);assert.equal(result.stdout,'');
  assert.equal(result.stderr,'Reminder synchronization could not start. Check server configuration.\n');
});

test('mid-page outage resumes from the last acknowledged home',async()=>{
  const ids=[uid(1),uid(2),uid(3)],seen=[];
  const ports={listHomes:async(after)=>ids.filter(id=>after===null||id>after),syncHome:async id=>{
    seen.push(id);if(id===ids[1]) throw new Error('outage');return 0;}};
  const result=await runReminderSweep(ports);
  assert.equal(result.status,'failed');assert.equal(result.cursor,ids[0]);
  ports.syncHome=async id=>{seen.push(id);return 0;};
  assert.equal((await runReminderSweep(ports,{after:result.cursor})).status,'complete');
  assert.deepEqual(seen,[ids[0],ids[1],ids[1],ids[2]]);
});
test('stalled and malformed pages are bounded and never advance the cursor',async()=>{
  const stalled=await runReminderSweep({listHomes:()=>new Promise(()=>{})},{timeoutMs:10});
  assert.equal(stalled.status,'failed');assert.equal(stalled.cursor,null);
  for(const page of [[uid(2),uid(1)],[uid(1),uid(1)],['bad'],{}]) {
    let syncs=0;
    const result=await runReminderSweep({listHomes:async()=>page,syncHome:async()=>{syncs++;return 0;}});
    assert.equal(result.status,'failed');assert.equal(syncs,0);
  }
});
test('missing provider cannot lease a real job; configuration rejects public keys and unsafe URLs',async()=>{
  let requests=0;
  const fetchImpl=async()=>{requests++;return Response.json(null);};
  const ports=createReminderPorts({url:'https://example.test',secretKey:'sb_secret_test',fetchImpl});
  assert.equal(await runReminderJob(ports),'unavailable');assert.equal(requests,0);
  for(const url of ['http://example.test','https://user:pass@example.test','https://example.test/?key=x']) {
    assert.throws(()=>createReminderPorts({url,secretKey:'sb_secret_test'}),/invalid_server_configuration/);
  }
  assert.throws(()=>createReminderPorts({url:'https://example.test',secretKey:'sb_publishable_test'}));
});
test('HTTP errors, redirects, malformed and oversized replies never expose provider details',async()=>{
  for(const factory of [()=>new Response('private detail',{status:403}),
    ()=>new Response(null,{status:302,headers:{location:'https://other.test'}}),
    ()=>new Response('not json'),()=>new Response('x'.repeat(131073))]) {
    const ports=createReminderPorts({url:'https://example.test',secretKey:'sb_secret_test',
      fetchImpl:async(url,options)=>{assert.equal(options.redirect,'error');return factory();}});
    await assert.rejects(ports.listHomes(null,100),{message:'rpc_unavailable'});
  }
});
test('legacy authorization and network timeouts are handled without unbounded waits',async()=>{
  const ports=createReminderPorts({url:'https://example.test',secretKey:'legacy-test',
    fetchImpl:async(url,options)=>{assert.equal(options.headers.Authorization,'Bearer legacy-test');return Response.json([]);}});
  assert.deepEqual(await ports.listHomes(null,100),[]);
  const hanging=createReminderPorts({url:'https://example.test',secretKey:'sb_secret_test',timeoutMs:10,
    fetchImpl:()=>new Promise(()=>{})});
  await assert.rejects(hanging.listHomes(null,100),{message:'rpc_unavailable'});
});
