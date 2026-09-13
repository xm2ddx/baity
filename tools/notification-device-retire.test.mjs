import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';
import {encryptDeviceToken} from '../supabase/functions/notification-device/crypto.mjs';
const encryptionKey={id:'local-test',base64:Buffer.alloc(32,9).toString('base64')};

test('the sender retires only a device of the attempt it is sending, under a live lease',async t=>{
  const {db,as,close}=await startDatabase();t.after(close);
  const rpc=async(user,name,args=[],role='authenticated')=>(await as(user,
    `select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) v`,args,role))[0].v;
  const svc=(name,args=[])=>rpc(1,name,args,'service_role');
  const register=async(c,raw)=>{
    const {envelope,hash}=await encryptDeviceToken(raw,c,encryptionKey);
    return svc('register_notification_device',[c.actor,c.session,c.installation,c.platform,envelope,hash]);
  };
  const ciphertext=async id=>(await db.query('select encrypted_token from private.device_tokens where id=$1',[id])).rows[0].encrypted_token;

  const mine=await register({actor:uid(1),session:uid(101),installation:uid(64000),platform:'android'},'mine-token-'.repeat(5));
  const theirs=await register({actor:uid(2),session:uid(102),installation:uid(64001),platform:'android'},'their-token-'.repeat(5));

  const home=await rpc(1,'create_home',['منزل','owner',uid(64010)]);
  const asset=await rpc(1,'create_asset',[home,null,'tv','جهاز',uid(64011)]);
  const hour=(await db.query("select extract(hour from now() at time zone 'UTC')::int h")).rows[0].h;
  const zone=hour<9?'Pacific/Kiritimati':'Etc/UTC';
  await rpc(1,'save_notification_preferences',[zone,true,'00:00','00:00',[0],0]);
  await db.query(`insert into public.maintenance_tasks(home_id,asset_id,title,due_on)
    values($1,$2,'متابعة',(now() at time zone $3)::date)`,[home,asset,zone]);
  await svc('sync_home_notifications',[home]);
  const job=await svc('lease_notification');

  assert.equal(await svc('retire_notification_device',[job.id,job.lease,mine]),false,'not yet sending');
  await svc('begin_notification_send',[job.id,job.lease]);
  assert.equal(await svc('retire_notification_device',[job.id,uid(9),mine]),false,'wrong lease');
  assert.equal(await svc('retire_notification_device',[job.id,job.lease,theirs]),false,'not this recipient');
  assert.notEqual(await ciphertext(theirs),null);
  await assert.rejects(rpc(1,'retire_notification_device',[job.id,job.lease,mine]),e=>e.code==='42501',
    'clients cannot call it');
  assert.notEqual(await ciphertext(mine),null);

  assert.equal(await svc('retire_notification_device',[job.id,job.lease,mine]),true);
  assert.equal(await ciphertext(mine),null);
  assert.deepEqual(await svc('resolve_notification_devices',[job.id,job.lease]),[]);
});
