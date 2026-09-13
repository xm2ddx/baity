import {test} from 'node:test';
import assert from 'node:assert/strict';
import {runReminderJob} from '../workers/notifications/reminder_job.mjs';

function fixture(overrides={}) {
  const finishes=[];
  const ports={lease:async()=>({id:'job',lease:'token'}),
    begin:async()=>({recipient:'recipient',event_key:'key',title:'بيتي',body:'تذكير'}),
    send:async()=>({status:'accepted',providerId:'message'}),
    finish:async(...args)=>{finishes.push(args);return true;},...overrides};
  return {ports,finishes};
}
test('idle and invalidated leases never touch the provider',async()=>{
  let calls=0;const send=async()=>{calls++;};
  assert.equal(await runReminderJob(fixture({lease:async()=>null,send}).ports),'idle');
  assert.equal(await runReminderJob(fixture({begin:async()=>null,send}).ports),'cancelled_or_deferred');
  assert.equal(calls,0);
});
test('only proven non-acceptance may retry',async()=>{
  for(const reply of [{status:'retryable'}, {status:'accepted'}, null, {status:'failed'}]) {
    const f=fixture({send:async()=>reply});
    assert.equal(await runReminderJob(f.ports),'uncertain');assert.equal(f.finishes[0][2],'uncertain');
  }
  const f=fixture({send:async()=>({status:'retryable',notAccepted:true})});
  assert.equal(await runReminderJob(f.ports),'retryable');
});
test('provider exceptions do not become automatic resend requests',async()=>{
  const f=fixture({send:async()=>{throw new Error('private provider details');}});
  assert.equal(await runReminderJob(f.ports),'uncertain');assert.equal(f.finishes[0][3],null);
});
test('a hung provider is bounded and recorded as uncertain with a fresh receipt signal',async()=>{
  let providerSignal;
  const f=fixture({send:async({signal})=>{providerSignal=signal;return new Promise(()=>{});}});
  assert.equal(await runReminderJob(f.ports,{timeoutMs:10}),'uncertain');
  assert.equal(providerSignal.aborted,true);assert.equal(f.finishes[0][4].aborted,false);
});
test('receipt outage does not resend an accepted message',async()=>{
  let sends=0;
  const f=fixture({send:async()=>{sends++;return {status:'accepted',providerId:'ok'};},
    finish:async()=>{throw new Error('outage');}});
  assert.equal(await runReminderJob(f.ports),'unrecorded');assert.equal(sends,1);
});
test('a hung receipt is bounded',async()=>{
  const f=fixture({finish:()=>new Promise(()=>{})});
  assert.equal(await runReminderJob(f.ports,{receiptTimeoutMs:10}),'unrecorded');
});
