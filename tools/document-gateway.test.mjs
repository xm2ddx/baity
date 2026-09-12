import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createDocumentHandler, GatewayError, digest, readBounded} from '../supabase/functions/documents-gateway/handler.mjs';
import {runDocumentJob} from '../workers/media/document_job.mjs';
import {uid} from './db-harness.mjs';

const bytes=new Uint8Array([1,2,3,4]);
const hash=await digest(bytes);
const context={document:uid(3),bucket:'bayti-private',key:uid(9),bytes:4,mime:'application/pdf',sha256:hash};
function fixture() {
  const calls=[];
  const ports={
    async authenticate(){calls.push('auth');return {actor:uid(1),session:uid(101)};},
    async begin(){calls.push('begin');return context;},
    async put(c,b){calls.push('put');assert.equal(c.key,context.key);assert.deepEqual(b,bytes);},
    async finish(i,id,size,sha){calls.push('finish');assert.equal(size,4);assert.equal(sha,hash);},
    async resolve(){calls.push('resolve');return context;},
    async get(){calls.push('get');return new Blob([bytes]).stream();},
  };
  return {ports,calls};
}
const request=(method='GET',query=`document=${uid(3)}`,body,headers={})=>new Request(`https://local.test/documents-gateway?${query}`,{
  method,headers:{Authorization:'Bearer synthetic-test-token',...headers},...(body?{body,duplex:'half'}:{}),
});
test('unauthenticated callers never touch storage',async()=>{
  const {ports,calls}=fixture(); const handler=createDocumentHandler(ports);
  const response=await handler(new Request(`https://local.test/?document=${uid(3)}`));
  assert.equal(response.status,401);assert.deepEqual(calls,[]);
});
test('upload computes hash on actual bytes and only returns quarantined metadata',async()=>{
  const {ports,calls}=fixture();
  const response=await createDocumentHandler(ports)(request('PUT',`intent=${uid(4)}`,bytes));
  assert.equal(response.status,202);assert.deepEqual(await response.json(),{document:uid(3),state:'quarantined'});
  assert.deepEqual(calls,['auth','begin','auth','put','finish']);
  assert.match(response.headers.get('cache-control'),/no-store/);
});
test('oversize, short bytes and false content length never reach storage',async()=>{
  for(const [body,headers,status] of [[new Uint8Array(5),{},413],[new Uint8Array(3),{},400],[bytes,{'Content-Length':'999'},400]]) {
    const {ports,calls}=fixture();const response=await createDocumentHandler(ports)(request('PUT',`intent=${uid(4)}`,body,headers));
    assert.equal(response.status,status);assert.ok(!calls.includes('put'));
  }
});
test('stalled ingress is cancelled with a bounded timeout',async()=>{
  const {ports,calls}=fixture();
  const stream=new ReadableStream({start(){}});
  const response=await createDocumentHandler(ports,{timeoutMs:20})(request('PUT',`intent=${uid(4)}`,stream));
  assert.equal(response.status,408);assert.ok(!calls.includes('put'));
});
test('storage or finalize outage never reports ready or leaks backend error details',async()=>{
  const {ports}=fixture();ports.finish=async()=>{throw new Error('secret bucket and SQL details');};
  const response=await createDocumentHandler(ports)(request('PUT',`intent=${uid(4)}`,bytes));
  assert.equal(response.status,503);assert.deepEqual(await response.json(),{error:'unavailable'});
});
test('download reauthorizes and returns an attachment, never a storage URL',async()=>{
  const {ports,calls}=fixture();const response=await createDocumentHandler(ports)(request());
  assert.equal(response.status,200);assert.deepEqual(new Uint8Array(await response.arrayBuffer()),bytes);
  assert.deepEqual(calls,['auth','resolve','get','resolve']);
  assert.match(response.headers.get('content-disposition'),/^attachment/);
  assert.equal(response.headers.get('x-content-type-options'),'nosniff');
  assert.match(response.headers.get('content-security-policy'),/sandbox/);
  assert.equal(response.headers.get('location'),null);
});
test('revocation during download withholds the buffered content',async()=>{
  const {ports}=fixture();let resolves=0;
  ports.resolve=async()=>{if(++resolves===2)throw new GatewayError(404,'not_found');return context;};
  const response=await createDocumentHandler(ports)(request());
  assert.equal(response.status,404);assert.deepEqual(await response.json(),{error:'not_found'});
});
test('changed or corrupted objects are not delivered',async()=>{
  const {ports}=fixture();ports.get=async()=>new Blob([new Uint8Array([9,9,9,9])]).stream();
  assert.equal((await createDocumentHandler(ports)(request())).status,503);
});
test('range and caller-supplied storage paths cannot bypass authorization',async()=>{
  const {ports,calls}=fixture();const handler=createDocumentHandler(ports);
  assert.equal((await handler(request('GET',`document=${uid(3)}`,null,{Range:'bytes=0-1'}))).status,416);
  assert.equal((await handler(request('GET',`document=${uid(3)}&bucket=other`))).status,400);
  assert.ok(!calls.includes('get'));
});
test('bounded body rejects unsafe allocation limits',async()=>{
  await assert.rejects(readBounded(new Blob([bytes]).stream(),Number.MAX_SAFE_INTEGER,new AbortController().signal),GatewayError);
});

const goodReport={verdict:'clean',decoded:true,malware:'clean',activeContent:false,sensitiveMetadata:false,definitionsAgeHours:1,mime:'application/pdf',pages:1};
function workerFixture() {
  const calls=[];
  const ports={
    async lease(){return {...context,job:uid(5),lease:uid(6)};},
    async read(){return new Blob([bytes]).stream();},
    async verify(){return goodReport;},
    async completeScan(){calls.push('scan-complete');},
    async remove(){calls.push('remove');},
    async exists(){return false;},
    async completePurge(){calls.push('purge-complete');},
  };
  return {ports,calls};
}
test('worker accepts only decoded, scanned, inactive content with fresh definitions',async()=>{
  const {ports,calls}=workerFixture();
  assert.equal(await runDocumentJob(ports,'scan_document'),'ready');
  assert.deepEqual(calls,['scan-complete']);
});
test('scanner outage, stale definitions and sensitive metadata never become clean',async()=>{
  for(const patch of [{malware:'unavailable'},{definitionsAgeHours:25},{activeContent:true},{sensitiveMetadata:true},{decoded:false}]) {
    const {ports,calls}=workerFixture();ports.verify=async()=>({...goodReport,...patch});
    await assert.rejects(runDocumentJob(ports,'scan_document'),/verification_unavailable/);
    assert.deepEqual(calls,[]);
  }
});
test('scan timeout leaves the lease retryable and never completes late',async()=>{
  const {ports,calls}=workerFixture();ports.verify=()=>new Promise(()=>{});
  await assert.rejects(runDocumentJob(ports,'scan_document',{timeoutMs:20}),/job_timeout/);
  assert.deepEqual(calls,[]);
});
test('purge needs confirmed absence after Storage deletion',async()=>{
  const {ports,calls}=workerFixture();ports.exists=async()=>{throw new Error('storage_outage');};
  await assert.rejects(runDocumentJob(ports,'purge_document'),/storage_outage/);
  assert.deepEqual(calls,['remove']);
  ports.exists=async()=>false;
  assert.equal(await runDocumentJob(ports,'purge_document'),'purged');
  assert.deepEqual(calls,['remove','remove','purge-complete']);
});
