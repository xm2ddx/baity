import { test } from 'node:test';
import assert from 'node:assert/strict';
import { startDatabase, uid } from './db-harness.mjs';

test('phase 4a manual warranties on real PostgreSQL', async (t) => {
  const { db, as, close } = await startDatabase();
  t.after(close);
  let sequence = 800;
  const key = () => uid(sequence++);
  const home = async (user) => (await as(user,'select public.create_home($1,$2,$3) id',['منزل','owner',key()]))[0].id;
  const h1 = await home(1), h2 = await home(2);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER'),($1,$4,'VIEWER')",[h1,uid(3),uid(4),uid(5)]);
  const asset = async (user,h) => (await as(user,'select public.create_asset($1,null,$2,$3,$4) id',[h,'tv','تلفاز',key()]))[0].id;
  const a1 = await asset(1,h1), a2 = await asset(2,h2);
  const fields = {provider:'المتجر',coverage_scope:'قطع الغيار',term_kind:'fixed',start_date:'2026-01-01',end_date:'2028-01-01',user_confirmed:true};
  const save = async (user,h,a,f=fields,id=null,revision=null,k=key()) =>
    (await as(user,'select public.save_warranty($1,$2,$3,$4,$5,$6) id',[h,a,id,revision,f,k]))[0].id;
  const list = (user,h=h1,a=a1) => as(user,'select * from public.list_asset_warranties($1,$2)',[h,a]);
  const rejects = async (promise,code) => assert.rejects(promise,error => error.code===code);
  let w1;

  await t.test('member creates multiple component warranties and records their own confirmation',async () => {
    w1 = await save(4,h1,a1);
    await save(4,h1,a1,{coverage_scope:'المحرك',term_kind:'lifetime'});
    const rows = await list(1);
    assert.equal(rows.length,2);
    const row = rows.find(w=>w.id===w1);
    assert.equal(row.verified_by,uid(4));
    assert.equal(row.verified_status,'user_verified');
    assert.ok(row.verified_at);
    assert.equal(rows.find(w=>w.id!==w1).end_date,null);
  });
  await t.test('raw and RPC reads isolate homes and exclude viewers even when the asset is shared',async () => {
    await as(1,'select public.grant_asset_scope($1,$2,$3)',[h1,uid(5),a1]);
    for (const user of [2,5,6]) {
      assert.deepEqual(await list(user),[]);
      assert.deepEqual(await as(user,'select * from public.warranties where home_id=$1',[h1]),[]);
      await rejects(save(user,h1,a1),'42501');
    }
    assert.equal((await list(3)).length,2);
    await rejects(as(1,'select * from public.list_asset_warranties($1,$2)',[h1,a1],'anon'),'42501');
  });
  await t.test('all direct writes and source/actor/revision forgery are denied',async () => {
    await rejects(as(1,"update public.warranties set provider='forged' where id=$1",[w1]),'42501');
    await rejects(as(1,'delete from public.warranties where id=$1',[w1]),'42501');
    await rejects(as(1,"insert into public.warranties(home_id,asset_id,coverage_scope,term_kind) values($1,$2,'x','unknown')",[h1,a1]),'42501');
    for (const extra of [{verified_status:'source_verified'},{created_by:uid(2)},{home_id:h2},{revision:10},{user_confirmed:'true'},{provider:{value:'hidden'}}]) {
      await rejects(save(1,h1,a1,{...fields,...extra}),'22023');
    }
  });
  await t.test('cross-home references are refused by commands and composite foreign keys',async () => {
    await rejects(save(1,h1,a2),'42501');
    await rejects(db.query("insert into public.warranties(home_id,asset_id,coverage_scope,term_kind) values($1,$2,'x','unknown')",[h1,a2]),'23503');
  });
  await t.test('fixed dates are required and bounded; lifetime and unknown never invent an expiry',async () => {
    for (const patch of [{end_date:null},{start_date:'2029-01-01'},{term_kind:'lifetime'},{term_kind:'unknown'}]) {
      await rejects(save(1,h1,a1,{...fields,...patch}),'23514');
    }
    for (const date of ['infinity','01/02/2026','2026-1-1']) {
      await rejects(save(1,h1,a1,{...fields,end_date:date}),'22023');
    }
    await rejects(save(1,h1,a1,{...fields,end_date:'2027-02-29'}),'22008');
    await rejects(save(1,h1,a1,{...fields,start_date:'1899-01-01'}),'23514');
    const id = await save(1,h1,a1,{coverage_scope:'غير محدد',term_kind:'unknown'});
    assert.equal((await list(1)).find(w=>w.id===id).end_date,null);
    await save(1,h1,a1,{...fields,start_date:null});
  });
  await t.test('payload limits and mandatory fields reject atomically',async () => {
    const before = (await list(1)).length;
    for (const f of [{},null,[],{...fields,coverage_scope:'   '},{...fields,term_kind:'forever'}]) {
      await rejects(save(1,h1,a1,f),'22023');
    }
    await rejects(save(1,h1,a1,{...fields,coverage_notes:'a'.repeat(2001)}),'23514');
    assert.equal((await list(1)).length,before);
  });
  await t.test('create retries return the same record; changing a payload with the same key fails',async () => {
    const k = key();
    const id = await save(1,h1,a1,fields,null,null,k);
    assert.equal(await save(1,h1,a1,fields,null,null,k),id);
    await rejects(save(1,h1,a1,{...fields,provider:'آخر'},null,null,k),'22023');
  });
  await t.test('edits check revisions, replay safely and clear old confirmation',async () => {
    const k = key(), edited = {...fields,user_confirmed:false,provider:'جديد'};
    assert.equal(await save(3,h1,a1,edited,w1,1,k),w1);
    assert.equal(await save(3,h1,a1,edited,w1,1,k),w1);
    const row = (await list(1)).find(w=>w.id===w1);
    assert.equal(row.revision,2);
    assert.equal(row.verified_status,'unverified');
    assert.equal(row.verified_at,null);
    assert.equal(row.verified_by,null);
    await rejects(save(1,h1,a1,fields,w1,1),'40001');
  });
  await t.test('member cannot delete history; owner deletion requires revision and is replayable',async () => {
    const args = [h1,w1,2,key()];
    await rejects(as(4,'select public.delete_warranty($1,$2,$3,$4)',args),'42501');
    await rejects(as(1,'select public.delete_warranty($1,$2,$3,$4)',[h1,w1,1,key()]),'40001');
    await as(1,'select public.delete_warranty($1,$2,$3,$4)',args);
    await as(1,'select public.delete_warranty($1,$2,$3,$4)',args);
    assert.ok(!(await list(1)).some(w=>w.id===w1));
  });
  await t.test('asset deletion cannot silently cascade warranty history',async () => {
    await rejects(as(1,'select public.delete_asset($1,$2)',[h1,a1]),'23503');
  });
  await t.test('revocation defeats both cached reads and idempotency replay',async () => {
    const k = key();
    await save(4,h1,a1,fields,null,null,k);
    await as(1,'select public.revoke_home_member($1,$2)',[h1,uid(4)]);
    assert.deepEqual(await list(4),[]);
    await rejects(save(4,h1,a1,fields,null,null,k),'42501');
  });
  await t.test('quota never exceeds the readable limit',async () => {
    const other = await asset(1,h1);
    for (let i=0;i<50;i++) await save(1,h1,other,{coverage_scope:`part ${i}`,term_kind:'unknown'});
    await rejects(save(1,h1,other),'22023');
    assert.equal((await list(1,h1,other)).length,50);
  });
  await t.test('deleting a home fences writes and purges its warranty metadata',async () => {
    await save(2,h2,a2);
    const challenge=(await as(2,'select public.begin_home_reauth($1,$2) id',[h2,'delete_home']))[0].id;
    await as(2,'select public.attest_home_reauth($1,$2,$3)',[uid(2),uid(102),challenge],'service_role');
    const job=(await as(2,'select public.delete_home($1,$2,1) id',[h2,challenge]))[0].id;
    assert.deepEqual(await list(2,h2,a2),[]);
    await rejects(save(2,h2,a2),'42501');
    await as(2,'select public.finish_empty_home_deletion($1)',[job],'service_role');
    await as(2,'select public.finish_empty_home_deletion($1)',[job],'service_role');
    assert.equal((await db.query('select count(*)::int n from public.warranties where home_id=$1',[h2])).rows[0].n,0);
  });
});
