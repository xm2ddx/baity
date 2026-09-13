import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';
import {encryptDeviceToken,decryptDeviceToken} from '../supabase/functions/notification-device/crypto.mjs';
import {createDeviceHandler,DeviceError} from '../supabase/functions/notification-device/handler.mjs';
const encryptionKey={id:'local-test',base64:Buffer.alloc(32,7).toString('base64')};
const token='test-fcm-token-'.repeat(5);

test('encrypted device registration, isolation, revocation and send resolution',async t=>{
  const {db,as,close}=await startDatabase();t.after(close);
  const rpc=async(user,name,args=[],role='authenticated')=>(await as(user,
    `select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) v`,args,role))[0].v;
  const svc=(name,args=[])=>rpc(1,name,args,'service_role');
  const context={actor:uid(1),session:uid(101),installation:uid(61000),platform:'android'};
  const register=async(c=context,raw=token)=>{
    const {envelope,hash}=await encryptDeviceToken(raw,c,encryptionKey);
    return svc('register_notification_device',[c.actor,c.session,c.installation,c.platform,envelope,hash]);
  };
  let device;
  await t.test('gateway writes ciphertext only and repeated registration keeps one installation',async()=>{
    const handler=createDeviceHandler({authenticate:async()=>({actor:context.actor,session:context.session}),
      encryptionKey:async()=>encryptionKey,register:async(c,e)=>svc('register_notification_device',
        [c.actor,c.session,c.installation,c.platform,e.envelope,e.hash])});
    const request=()=>new Request('https://local.test',{method:'POST',headers:{Authorization:'Bearer test','Content-Type':'application/json'},
      body:JSON.stringify({installation:context.installation,platform:context.platform,token})});
    const response=await handler(request());assert.equal(response.status,200);device=(await response.json()).id;
    assert.equal((await (await handler(request())).json()).id,device);
    const rows=(await db.query('select * from private.device_tokens')).rows;
    assert.equal(rows.length,1);assert.equal(JSON.stringify(rows).includes(token),false);
    assert.equal(await decryptDeviceToken(rows[0].encrypted_token,context,{[encryptionKey.id]:encryptionKey.base64}),token);
    const mine=await rpc(1,'list_my_notification_devices');assert.equal(mine.length,1);assert.equal(mine[0].active,true);
    for(const field of ['token_hash','encrypted_token','session_id','installation_id','user_id']) assert.equal(field in mine[0],false);
    assert.deepEqual(await rpc(2,'list_my_notification_devices'),[]);
  });
  await t.test('only gateway can register and token or installation cannot be stolen by another live account',async()=>{
    await assert.rejects(as(1,'select * from private.device_tokens'),e=>e.code==='42501');
    const encrypted=await encryptDeviceToken(token,context,encryptionKey);
    await assert.rejects(rpc(1,'register_notification_device',[context.actor,context.session,context.installation,'android',encrypted.envelope,encrypted.hash]),e=>e.code==='42501');
    await assert.rejects(register({...context,actor:uid(2),session:uid(102)},'another-token-'.repeat(5)),e=>e.code==='42501');
    await assert.rejects(register({...context,actor:uid(2),session:uid(102),installation:uid(61001)}),e=>e.code==='42501');
    assert.equal(await rpc(2,'revoke_notification_device',[device]),false);
  });
  await t.test('rotation invalidates the old token without creating a second device',async()=>{
    assert.equal(await register(context,token+'rotated'),device);
    const row=(await db.query('select * from private.device_tokens where id=$1',[device])).rows[0];
    assert.equal(await decryptDeviceToken(row.encrypted_token,context,{[encryptionKey.id]:encryptionKey.base64}),token+'rotated');
  });
  await t.test('send target resolution checks lease, membership, session and encrypted context',async()=>{
    const home=await rpc(1,'create_home',['منزل','owner',uid(61010)]);
    const asset=await rpc(1,'create_asset',[home,null,'tv','جهاز',uid(61011)]);
    const hour=(await db.query("select extract(hour from now() at time zone 'UTC')::int h")).rows[0].h;
    const zone=hour<9?'Pacific/Kiritimati':'Etc/UTC';
    await rpc(1,'save_notification_preferences',[zone,true,'00:00','00:00',[0],0]);
    await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
      values($1,$2,'متابعة',(now() at time zone $3)::date)`,[home,asset,zone]);
    await svc('sync_home_notifications',[home]);const job=await svc('lease_notification');
    assert.deepEqual(await svc('resolve_notification_devices',[job.id,job.lease]),[],'pre-send lease cannot resolve tokens');
    await svc('begin_notification_send',[job.id,job.lease]);
    const targets=await svc('resolve_notification_devices',[job.id,job.lease]);assert.equal(targets.length,1);
    assert.equal(targets[0].device,device);
    assert.deepEqual(await svc('resolve_notification_devices',[job.id,uid(9)]),[]);
    await rpc(1,'revoke_notification_device',[device]);
    assert.deepEqual(await svc('resolve_notification_devices',[job.id,job.lease]),[]);
    assert.equal((await db.query('select encrypted_token from private.device_tokens where id=$1',[device])).rows[0].encrypted_token,null);
    await assert.rejects(register(),e=>e.code==='42501','revoked session binding cannot be silently re-enabled');
  });
  await t.test('new sign-in can rebind; signing out wipes the encrypted token immediately',async()=>{
    await db.query('insert into auth.sessions(id,user_id) values($1,$2)',[uid(61999),uid(1)]);
    const newer={...context,session:uid(61999)};assert.equal(await register(newer),device);
    await db.query('insert into private.revoked_sessions(session_id,user_id) values($1,$2)',[uid(61999),uid(1)]);
    assert.equal((await db.query('select encrypted_token from private.device_tokens where id=$1',[device])).rows[0].encrypted_token,null);
    await assert.rejects(register(newer),e=>e.code==='42501');
    // The app's existing logout RPC also activates this trigger.
    const other={actor:uid(2),session:uid(102),installation:uid(62000),platform:'ios'};
    const otherId=await register(other,'other-token-'.repeat(5));
    await rpc(2,'revoke_current_session');
    assert.equal((await db.query('select encrypted_token from private.device_tokens where id=$1',[otherId])).rows[0].encrypted_token,null);
  });
  await t.test('server quota bounds stored device metadata',async()=>{
    const c={actor:uid(3),session:uid(103),platform:'android'};
    for(let i=0;i<20;i++) await register({...c,installation:uid(63000+i)},token+i);
    await assert.rejects(register({...c,installation:uid(63020)},token+'extra'),e=>e.code==='22023');
    assert.equal((await rpc(3,'list_my_notification_devices')).length,20);
  });
});

test('AES-GCM is randomized and authenticates the full device context',async()=>{
  const context={actor:uid(1),session:uid(101),installation:uid(11),platform:'android'};
  const a=await encryptDeviceToken(token,context,encryptionKey),b=await encryptDeviceToken(token,context,encryptionKey);
  assert.notEqual(a.envelope.ciphertext,b.envelope.ciphertext);assert.equal(a.hash,b.hash);
  const keyring={[encryptionKey.id]:encryptionKey.base64};
  for(const field of ['actor','session','installation','platform']) {
    await assert.rejects(decryptDeviceToken(a.envelope,{...context,[field]:'different'},keyring));
  }
  await assert.rejects(decryptDeviceToken({...a.envelope,ciphertext:a.envelope.ciphertext.slice(0,-4)+'AAAA'},context,keyring));
  await assert.rejects(decryptDeviceToken(a.envelope,context,{}));
});

test('gateway rejects unverified identities, oversized bodies and unexpected client authority',async()=>{
  let registrations=0;
  const ports={authenticate:async()=>({actor:uid(1),session:uid(101)}),encryptionKey:async()=>encryptionKey,
    register:async()=>{registrations++;return uid(1);}};
  const request=(body,authorization='Bearer test')=>new Request('https://local.test',{method:'POST',
    headers:{'Content-Type':'application/json',Authorization:authorization},body:JSON.stringify(body)});
  const body={installation:uid(11),platform:'android',token};
  const handler=createDeviceHandler(ports);
  assert.equal((await handler(request(body,''))).status,401);
  assert.equal((await handler(request({...body,actor:uid(2)}))).status,400);
  assert.equal((await handler(request({...body,token:'x'.repeat(13000)}))).status,413);
  assert.equal((await handler(request({...body,platform:'web'}))).status,400);
  const denied=createDeviceHandler({...ports,authenticate:async()=>{throw new DeviceError(401);}});
  assert.equal((await denied(request(body))).status,401);assert.equal(registrations,0);
  const unconfigured=createDeviceHandler({...ports,encryptionKey:async()=>({id:'',base64:''})});
  assert.equal((await unconfigured(request(body))).status,503);assert.equal(registrations,0,'no plaintext fallback');
});
test('gateway timeouts never expose tokens or claim successful registration',async()=>{
  const handler=createDeviceHandler({authenticate:()=>new Promise(()=>{})},{timeoutMs:10});
  const result=await handler(new Request('https://local.test',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer test'},body:'{}'}));
  assert.equal(result.status,503);assert.deepEqual(await result.json(),{error:'device_request_failed'});
});
