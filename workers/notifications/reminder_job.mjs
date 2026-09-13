/** One bounded send attempt. No real provider is configured by this module.
 * ports.send must only return retryable/failed + notAccepted:true when the
 * provider definitively rejected the message. Timeout/exception is ambiguous.
 * Provider acceptance is not proof of delivery to a phone.
 */
export async function runReminderJob(ports, {timeoutMs=20000, receiptTimeoutMs=5000}={}) {
  const abort=new AbortController();
  let timer;
  const expired=new Promise((_,reject)=>{
    timer=setTimeout(()=>{abort.abort();reject(new Error('timeout'));},timeoutMs);
  });
  const bounded=promise=>Promise.race([promise,expired]);
  let job, began=false, result='uncertain', providerId=null;
  try {
    job=await bounded(ports.lease(abort.signal));
    if(!job) return 'idle';
    began=true;
    const message=await bounded(ports.begin(job.id,job.lease,abort.signal));
    if(!message) return 'cancelled_or_deferred';
    // id and lease let a real provider resolve this attempt's device tokens.
    const reply=await bounded(ports.send({id:job.id,lease:job.lease,recipient:message.recipient,
      idempotencyKey:message.event_key,title:message.title,body:message.body,signal:abort.signal}));
    if(reply?.status==='accepted' && typeof reply.providerId==='string'
      && reply.providerId.trim() && reply.providerId.length<=200) {
      result='accepted'; providerId=reply.providerId;
    } else if(['retryable','failed'].includes(reply?.status) && reply.notAccepted===true) {
      result=reply.status;
    }
  } catch (_) {
    // Do not log provider payloads, recipient identifiers or exception details.
    if(!job || !began) return 'unavailable';
  } finally { clearTimeout(timer); }
  // A separate bounded receipt attempt remains possible after send timeout.
  const receiptAbort=new AbortController();
  let receiptTimer;
  try {
    const timeout=new Promise((_,reject)=>{
      receiptTimer=setTimeout(()=>{receiptAbort.abort();reject(new Error('receipt_timeout'));},receiptTimeoutMs);
    });
    const recorded=await Promise.race([
      ports.finish(job.id,job.lease,result,providerId,receiptAbort.signal),timeout]);
    return recorded ? result : 'unrecorded';
  } catch (_) { return 'unrecorded'; }
  finally { clearTimeout(receiptTimer); }
}
