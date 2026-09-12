import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';

test('private documents control plane in PostgreSQL',async t=>{
  const {db,as,close}=await startDatabase(); t.after(close);
  let sequence=3000; const key=()=>uid(sequence++);
  const hash='a'.repeat(64);
  const rpc=async(user,name,args=[],service=false)=>as(user,`select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) value`,args,service?'service_role':'authenticated');
  const value=async(...args)=>(await rpc(...args))[0].value;
  const deny=(promise,code='42501')=>assert.rejects(promise,error=>error.code===code);
  const h1=await value(1,'create_home',['منزل أول','owner',key()]);
  const h2=await value(2,'create_home',['منزل ثان','owner',key()]);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'ADMIN'),($1,$3,'MEMBER'),($1,$4,'VIEWER')",[h1,uid(3),uid(4),uid(5)]);
  const a1=await value(1,'create_asset',[h1,null,'tv','تلفاز',key()]);
  const a2=await value(2,'create_asset',[h2,null,'tv','تلفاز',key()]);
  const reserve=(user=1,home=h1,k=key(),bytes=4,mime='application/pdf',consent='document-upload-v1')=>value(user,'request_document_upload',[home,'وثيقة','invoice',bytes,mime,consent,k]);
  const ingress=(user,intent)=>value(user,'begin_document_ingress',[uid(user),uid(100+user),intent],true);
  const received=(user,intent)=>rpc(user,'finish_document_ingress',[uid(user),uid(100+user),intent,4,hash],true);
  const lease=kind=>value(1,'lease_document_job',[kind],true);
  const attest=(job,overrides={})=>rpc(1,'complete_document_scan',[job.job,job.lease,'clean',
    overrides.mime??'application/pdf',overrides.hash??hash,4,overrides.pages??1,overrides.width??null,overrides.height??null],true);
  const ready=async(user=1,home=h1)=>{
    const intent=await reserve(user,home); const context=await ingress(user,intent);
    await received(user,intent); const job=await lease('scan_document');
    assert.equal(job.document,context.document); await attest(job); return context.document;
  };
  const list=user=>as(user,'select * from public.list_documents($1)',[h1]);
  const content=(user,doc)=>value(user,'resolve_document_content',[uid(user),uid(100+user),doc],true);
  let shared,own;

  await t.test('intake is disabled until the operator configures storage and scanner',async()=>{
    await deny(reserve(),'55000');
    await db.exec("update public.feature_flags set enabled=true where key='private_document_upload'");
  });
  await t.test('explicit consent, MIME, image limit and size are checked before quota reservation',async()=>{
    await deny(reserve(1,h1,key(),4,'application/pdf','wrong'),'22023');
    await deny(reserve(1,h1,key(),4,'text/html'),'22023');
    await deny(reserve(1,h1,key(),15728641,'image/png'),'22023');
    await deny(reserve(1,h1,key(),20971521),'22023');
    await deny(reserve(5)); await deny(reserve(2));
    assert.equal((await db.query('select count(*)::int n from public.documents')).rows[0].n,0);
  });
  await t.test('a retried reservation is atomic and consent is recorded once',async()=>{
    const k=key(); const id=await reserve(1,h1,k);
    assert.equal(await reserve(1,h1,k),id);
    await deny(reserve(1,h1,k,5),'22023');
    assert.equal((await as(1,'select * from public.consent_events')).length,1);
    assert.equal((await as(4,'select * from public.consent_events')).length,0);
    const c=await ingress(1,id);
    assert.ok(c.key); assert.ok(!c.key.includes('وثيقة'));
    await deny(ingress(1,id)); // one ingress lease, no overwrite
    await received(1,id); await attest(await lease('scan_document'));
    shared=c.document;
  });
  await t.test('object metadata and privileged ingress cannot be accessed by app roles',async()=>{
    for(const table of ['public.documents','public.document_links','public.evidence_sources','private.upload_intents','private.outbox_jobs']) {
      await deny(as(1,`select * from ${table}`));
    }
    await deny(rpc(1,'resolve_document_content',[uid(1),uid(101),shared]));
    await deny(as(1,"update public.documents set state='ready' where id=$1",[shared]));
    const row=(await list(1))[0];
    assert.deepEqual(Object.keys(row).sort(),['byte_size','id','kind','revision','state','title']);
  });
  await t.test('member own uploads and explicit shares are separate from asset links',async()=>{
    own=await ready(4);
    await rpc(1,'link_document',[h1,shared,a1,null,true]);
    assert.deepEqual((await list(4)).map(d=>d.id),[own]);
    await deny(content(4,shared)); await deny(content(5,shared)); await deny(content(2,shared));
    await rpc(1,'grant_document_scope',[h1,uid(5),shared,true]);
    assert.equal((await list(5)).length,1); assert.ok((await content(5,shared)).sha256);
    await rpc(1,'grant_document_scope',[h1,uid(5),shared,false]);
    await deny(content(5,shared));
    assert.ok((await content(3,own)).key);
    await deny(rpc(4,'grant_document_scope',[h1,uid(5),own,true]));
  });
  await t.test('links have real composite targets and cannot cross homes',async()=>{
    await deny(rpc(1,'link_document',[h1,shared,a2,null,true]),'23503');
    await deny(rpc(1,'link_document',[h1,shared,null,null,true]),'22023');
    await rpc(1,'link_document',[h1,shared,a1,null,true]);
    assert.equal((await db.query('select count(*)::int n from public.document_links where document_id=$1',[shared])).rows[0].n,1);
  });
  await t.test('all ingress transitions recheck identity, byte count, expiry and generation',async()=>{
    const id=await reserve(4); const c=await ingress(4,id);
    await deny(value(1,'finish_document_ingress',[uid(4),uid(104),id,3,hash],true));
    await deny(value(1,'finish_document_ingress',[uid(1),uid(101),id,4,hash],true));
    await deny(content(4,c.document));
    await received(4,id);
    const job=await lease('scan_document');
    await deny(attest(job,{hash:'b'.repeat(64)}),'22023');
    await deny(attest(job,{pages:101}),'22023');
    await deny(attest(job,{mime:'image/png',width:12000,height:12000}),'22023');
    await attest(job);
  });
  await t.test('expired scan leases cannot publish and can be retried with a fresh lease',async()=>{
    const id=await reserve(); await ingress(1,id); await received(1,id);
    const stale=await lease('scan_document');
    await db.query("update private.outbox_jobs set leased_until=now()-interval '1 second' where id=$1",[stale.job]);
    const fresh=await lease('scan_document'); assert.notEqual(stale.lease,fresh.lease);
    await deny(attest(stale)); await attest(fresh);
  });
  await t.test('an expired reservation is denied and scheduled for safe cleanup',async()=>{
    const id=await reserve();
    await db.query("update private.upload_intents set expires_at=now()-interval '3 minutes' where id=$1",[id]);
    await deny(ingress(1,id));
    assert.equal(await value(1,'sweep_document_jobs',[],true),1);
    const job=await lease('purge_document'); assert.ok(job);
    await rpc(1,'complete_document_purge',[job.job,job.lease],true);
  });
  await t.test('deletion invalidates an in-flight scan and waits for old ingress to drain',async()=>{
    const id=await reserve(); const c=await ingress(1,id); await received(1,id); const scan=await lease('scan_document');
    await deny(rpc(4,'delete_document',[h1,c.document,2]));
    await rpc(1,'delete_document',[h1,c.document,2]);
    await deny(attest(scan)); await deny(content(1,c.document));
    assert.equal(await lease('purge_document'),null);
    await db.query("update private.upload_intents set expires_at=now()-interval '3 minutes' where id=$1",[id]);
    const purge=await lease('purge_document');
    await deny(rpc(1,'complete_document_purge',[purge.job,key()],true));
    await rpc(1,'complete_document_purge',[purge.job,purge.lease],true);
  });
  await t.test('warranty evidence is permission-filtered and purge clears verification atomically',async()=>{
    const w=await value(1,'save_warranty',[h1,a1,null,null,{coverage_scope:'محرك',term_kind:'unknown',user_confirmed:true},key()]);
    await rpc(1,'attach_warranty_evidence',[h1,w,shared,'صفحة 1',1,key()]);
    assert.equal((await as(1,'select * from public.list_warranty_evidence($1,$2)',[h1,w])).length,1);
    assert.deepEqual(await as(4,'select * from public.list_warranty_evidence($1,$2)',[h1,w]),[]);
    const row=(await list(1)).find(d=>d.id===shared);
    await rpc(1,'delete_document',[h1,shared,row.revision]);
    await db.query("update private.upload_intents set expires_at=now()-interval '3 minutes' where document_id=$1",[shared]);
    const job=await lease('purge_document'); await rpc(1,'complete_document_purge',[job.job,job.lease],true);
    const warranty=(await db.query('select * from public.warranties where id=$1',[w])).rows[0];
    assert.equal(warranty.provenance_id,null); assert.equal(warranty.verified_status,'unverified');
  });
  await t.test('restrictive storage policy resists a broad permissive policy',async()=>{
    await db.query("insert into storage.objects(bucket_id,name) values('bayti-private','secret')");
    assert.deepEqual(await as(1,'select * from storage.objects'),[]);
    await deny(as(1,"insert into storage.objects(bucket_id,name) values('bayti-private','evil')"));
    assert.deepEqual(await as(1,"update storage.objects set name='evil' returning *"),[]);
    assert.deepEqual(await as(1,'delete from storage.objects returning *'),[]);
    assert.equal((await db.query("select public from storage.buckets where id='bayti-private'")).rows[0].public,false);
  });
  await t.test('removed sessions immediately lose ready content access',async()=>{
    await rpc(4,'revoke_current_session'); await deny(content(4,own));
  });
  await t.test('document pagination covers more than the API row limit without skipping rows',async()=>{
    await db.query("insert into public.documents(home_id,title,kind,byte_size,created_by) select $1,'fixture '||n,'other',1,$2 from generate_series(1,210) n",[h1,uid(1)]);
    const ids=[];let after=null;
    do {
      const page=await as(1,'select * from public.list_documents($1,$2)',[h1,after]);
      assert.ok(page.length<=100);
      ids.push(...page.map(d=>d.id));
      after=page.length===100?page.at(-1).id:null;
    } while(after);
    assert.equal(new Set(ids).size,ids.length);
    assert.equal(ids.length,(await db.query("select count(*)::int n from public.documents where home_id=$1 and state<>'deleting'",[h1])).rows[0].n);
  });
  await t.test('home deletion retains object paths until a confirmed purge',async()=>{
    const doc=await ready(2,h2);
    const challenge=await value(2,'begin_home_reauth',[h2,'delete_home']);
    await rpc(2,'attest_home_reauth',[uid(2),uid(102),challenge],true);
    const deletion=await value(2,'delete_home',[h2,challenge,1]);
    await deny(content(2,doc));
    await deny(rpc(2,'finish_empty_home_deletion',[deletion],true),'P0001');
    await value(1,'sweep_document_jobs',[],true);
    await db.query("update private.upload_intents set expires_at=now()-interval '3 minutes' where document_id=$1",[doc]);
    const job=await lease('purge_document'); await rpc(1,'complete_document_purge',[job.job,job.lease],true);
    await rpc(2,'finish_empty_home_deletion',[deletion],true);
    assert.equal((await db.query('select * from public.homes where id=$1',[h2])).rows.length,0);
  });
});
