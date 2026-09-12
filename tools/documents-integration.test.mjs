import {test} from 'node:test';
import assert from 'node:assert/strict';
import {startDatabase,uid} from './db-harness.mjs';
import {createDocumentHandler,GatewayError} from '../supabase/functions/documents-gateway/handler.mjs';
import {runDocumentJob} from '../workers/media/document_job.mjs';

test('HTTP gateway, real SQL and worker orchestration share one document lifecycle',async t=>{
  const {db,as,close}=await startDatabase();t.after(close);
  const rpc=async(name,args,user=1,service=true)=>{
    try {
      return (await as(user,`select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) value`,args,service?'service_role':'authenticated'))[0].value;
    } catch(error) {
      if(error.code==='42501')throw new GatewayError(404,'not_found');
      throw error;
    }
  };
  const home=await rpc('create_home',['منزل الاختبار','owner',uid(9000)],1,false);
  await db.query("insert into public.home_members(home_id,user_id,role) values($1,$2,'VIEWER')",[home,uid(5)]);
  await db.exec("update public.feature_flags set enabled=true where key='private_document_upload'");
  const bytes=new TextEncoder().encode('synthetic fixture; no real malware scan claimed');
  const intent=await rpc('request_document_upload',[home,'وثيقة مصطنعة','manual',bytes.length,'application/pdf','document-upload-v1',uid(9001)],1,false);
  const objects=new Map();
  const handler=createDocumentHandler({
    async authenticate(token){
      const user=token==='Bearer owner-fixture'?1:token==='Bearer viewer-fixture'?5:0;
      if(!user)throw new GatewayError(401,'unauthenticated');
      return {actor:uid(user),session:uid(100+user)};
    },
    begin:(i,id)=>rpc('begin_document_ingress',[i.actor,i.session,id]),
    finish:(i,id,count,hash)=>rpc('finish_document_ingress',[i.actor,i.session,id,count,hash]),
    resolve:(i,id)=>rpc('resolve_document_content',[i.actor,i.session,id]),
    async put(c,data){assert.ok(!objects.has(c.key),'no overwrite');objects.set(c.key,data);},
    async get(c){if(!objects.has(c.key))throw new GatewayError();return new Blob([objects.get(c.key)]).stream();},
  });
  const request=(method,query,token='owner-fixture',body)=>new Request(`https://local.test/?${query}`,{
    method,headers:{Authorization:`Bearer ${token}`},...(body?{body,duplex:'half'}:{}),
  });
  const uploaded=await handler(request('PUT',`intent=${intent}`,'owner-fixture',bytes));
  assert.equal(uploaded.status,202);const document=(await uploaded.json()).document;
  assert.equal((await handler(request('GET',`document=${document}`))).status,404,'quarantined is not downloadable');
  const ports={
    lease:kind=>rpc('lease_document_job',[kind]),
    async read(job){return new Blob([objects.get(job.key)]).stream();},
    // Test double deliberately explicit: integration tests the attestation
    // boundary, not whether a file is actually safe or parsable.
    async verify(){return {verdict:'clean',decoded:true,malware:'clean',activeContent:false,sensitiveMetadata:false,
      definitionsAgeHours:0,mime:'application/pdf',pages:1};},
    completeScan:(job,r)=>rpc('complete_document_scan',[job.job,job.lease,r.verdict,r.mime,r.sha256,r.bytes,r.pages,null,null]),
    async remove(job){objects.delete(job.key);},
    async exists(job){return objects.has(job.key);},
    completePurge:job=>rpc('complete_document_purge',[job.job,job.lease]),
  };
  assert.equal(await runDocumentJob(ports,'scan_document'),'ready');
  const download=await handler(request('GET',`document=${document}`));
  assert.equal(download.status,200);assert.deepEqual(new Uint8Array(await download.arrayBuffer()),bytes);
  assert.equal((await handler(request('GET',`document=${document}`,'viewer-fixture'))).status,404);
  await rpc('grant_document_scope',[home,uid(5),document,true],1,false);
  assert.equal((await handler(request('GET',`document=${document}`,'viewer-fixture'))).status,200);
  await rpc('grant_document_scope',[home,uid(5),document,false],1,false);
  assert.equal((await handler(request('GET',`document=${document}`,'viewer-fixture'))).status,404);
  const revision=(await db.query('select revision from public.documents where id=$1',[document])).rows[0].revision;
  await rpc('delete_document',[home,document,revision],1,false);
  assert.equal((await handler(request('GET',`document=${document}`))).status,404);
  assert.equal(await runDocumentJob(ports,'purge_document'),'idle','drain interval must elapse before purging');
  await db.query("update private.upload_intents set expires_at=now()-interval '3 minutes' where document_id=$1",[document]);
  assert.equal(await runDocumentJob(ports,'purge_document'),'purged');
  assert.equal(objects.size,0);
  assert.equal((await db.query('select count(*)::int n from public.documents')).rows[0].n,0);
});
