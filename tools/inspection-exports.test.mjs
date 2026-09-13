import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';

test('selected inspection exports are private, fixed and expiring', async t => {
  const {db,as,close} = await startDatabase(); t.after(close);
  let sequence=21000;
  const key=()=>uid(sequence++);
  const call=async(user,name,args)=>(await as(user,`select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) v`,args))[0].v;
  const denied=p=>assert.rejects(p,e=>e.code==='42501');
  const h=await call(1,'create_home',['بيتي','owner',key()]);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'VIEWER')",[h,uid(2),uid(3)]);
  await db.query("insert into public.rooms(home_id,name) values($1,'الصالة'),($1,'المطبخ')",[h]);
  const r=await call(1,'start_inspection',[h,'periodic',null,key()]);
  const read=()=>call(1,'get_inspection_report',[h,r]);
  const item=(await read()).items[0];
  const photo=(await db.query(`insert into public.documents(home_id,title,kind,state,byte_size,detected_mime,sha256,page_count,created_by)
    values($1,'صورة خاصة','inspection_report','ready',100,'image/png',decode(repeat('ab',32),'hex'),1,$2) returning id`,[h,uid(1)])).rows[0].id;
  await call(1,'attach_inspection_media',[h,r,item.id,photo,key()]);
  const request=(user=1,items=[item.id],notes=false,k=key())=>call(user,'request_inspection_export',[h,r,(latest.revision),items,notes,false,k]);
  let latest=await read();
  await t.test('rejects draft and invalid selections',async()=>{
    await assert.rejects(request(),e=>e.message==='export_requires_finalized');
    await call(1,'update_inspection_report',[h,r,'12.345',null,null,null,'ملاحظة خاصة',latest.revision]);
    latest=await read();
    await call(1,'finalize_inspection',[h,r,latest.revision]); latest=await read();
    for(const items of [[],[item.id,item.id],[uid(999)]]) {
      await assert.rejects(request(1,items),e=>e.message==='invalid_selection');
    }
  });
  let receipt;
  await t.test('same retry returns one snapshot; different scope conflicts',async()=>{
    const k=key(); receipt=await request(1,[item.id],false,k);
    assert.equal((await request(1,[item.id],false,k)).id,receipt.id);
    await assert.rejects(request(1,[item.id],true,k),e=>e.message==='idempotency_conflict');
    const data=await call(1,'read_inspection_export',[h,receipt.id]);
    assert.equal(data.version,1); assert.equal(data.items.length,1);
    assert.equal(data.omitted_items,1); assert.equal(data.not_inspected_items,1);
    assert.equal(data.report.electricity_reading_kwh,'12.345');
    assert.ok(!('notes' in data.report)); assert.ok(!('notes' in data.items[0]));
    assert.ok(!('media_manifest' in data.items[0]));
    assert.equal(data.creator_identity_included,false);
    await db.query("update public.homes set name='اسم جديد' where id=$1",[h]);
    assert.deepEqual(await call(1,'read_inspection_export',[h,receipt.id]),data);
    const withNotes=await request(1,[item.id],true);
    assert.equal((await call(1,'read_inspection_export',[h,withNotes.id])).report.notes,'ملاحظة خاصة');
  });
  await t.test('even another admin cannot read the requestor export; tables are closed',async()=>{
    await denied(call(2,'read_inspection_export',[h,receipt.id]));
    await denied(request(3)); await denied(request(4));
    await denied(as(1,'select * from public.export_jobs'));
    await denied(call(1,'purge_expired_exports',[]));
  });
  await t.test('an opted-in manifest carries server hashes and rechecks content availability',async()=>{
    const receipt=await call(1,'request_inspection_export',[h,r,latest.revision,[item.id],false,true,key()]);
    const payload=await call(1,'read_inspection_export',[h,receipt.id]);
    assert.equal(payload.items[0].media_manifest[0].sha256,'ab'.repeat(32));
    assert.equal(payload.items[0].media_manifest[0].content_included,false);
    assert.ok(!JSON.stringify(payload).includes('object_key'));
    await db.query("update public.documents set state='rejected' where id=$1",[photo]);
    await denied(call(1,'read_inspection_export',[h,receipt.id]));
    await db.query("update public.documents set state='ready' where id=$1",[photo]);
    assert.deepEqual(await call(1,'read_inspection_export',[h,receipt.id]),payload);
  });
  await t.test('membership and session revocation apply to download',async()=>{
    const admin=await request(2);
    await db.query('delete from public.home_members where home_id=$1 and user_id=$2',[h,uid(2)]);
    await denied(call(2,'read_inspection_export',[h,admin.id]));
    await call(1,'revoke_current_session',[]);
    await denied(call(1,'read_inspection_export',[h,receipt.id]));
    await db.query('delete from private.revoked_sessions where session_id=$1',[uid(101)]);
  });
  await t.test('expired output is inaccessible and service cleanup is bounded',async()=>{
    await db.query("update public.export_jobs set expires_at=now()-interval '1 second' where id=$1",[receipt.id]);
    await denied(call(1,'read_inspection_export',[h,receipt.id]));
    const purged=await as(1,'select public.purge_expired_exports() n',[],'service_role');
    assert.equal(purged[0].n,1);
  });
  await t.test('starting home deletion clears every stored export',async()=>{
    await db.query("update public.homes set lifecycle='deleting',deletion_generation=deletion_generation+1 where id=$1",[h]);
    assert.equal((await db.query('select count(*)::int n from public.export_jobs where home_id=$1',[h])).rows[0].n,0);
  });
});
