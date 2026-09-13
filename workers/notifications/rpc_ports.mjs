/** Server-only HTTP adapter; never imported by the mobile application.
 * Uses only fixed RPC names, bounded responses and redirects disabled.
 */
export function createReminderPorts({url,secretKey,send,fetchImpl=fetch,timeoutMs=10000}) {
  let base;
  try {base=new URL(url);}catch(_){throw new Error('invalid_server_configuration');}
  const local=['localhost','127.0.0.1','[::1]'].includes(base.hostname);
  if((base.protocol!=='https:' && !(base.protocol==='http:'&&local)) || base.username||base.password
    ||base.search||base.hash||base.pathname!=='/' ||typeof secretKey!=='string'||!secretKey.trim()
    ||secretKey.startsWith('sb_publishable_')||!Number.isInteger(timeoutMs)||timeoutMs<1||timeoutMs>30000)
    throw new Error('invalid_server_configuration');
  async function rpc(name,params,signal) {
    const abort=new AbortController();
    const cancel=()=>abort.abort();
    let timer;
    signal?.addEventListener('abort',cancel,{once:true});
    if(signal?.aborted) abort.abort();
    const timeout=new Promise((_,reject)=>{
      timer=setTimeout(()=>{abort.abort();reject(new Error('rpc_unavailable'));},timeoutMs);
    });
    try {
      const request=async()=>{
        const headers={'Content-Type':'application/json',apikey:secretKey};
        // New secret keys are API keys, not JWTs; legacy service_role uses both.
        if(!secretKey.startsWith('sb_secret_')) headers.Authorization=`Bearer ${secretKey}`;
        const response=await fetchImpl(new URL(`rest/v1/rpc/${name}`,base),{
          method:'POST',headers,body:JSON.stringify(params),signal:abort.signal,redirect:'error'});
        if(!response.ok) {await response.body?.cancel();throw new Error('rpc_unavailable');}
        const reader=response.body?.getReader();if(!reader) throw new Error('rpc_unavailable');
        const chunks=[];let size=0;
        try {
          while(true){const {done,value}=await reader.read();if(done) break;
            size+=value.byteLength;if(size>131072){await reader.cancel();throw new Error('rpc_unavailable');} chunks.push(value);}
        } finally {reader.releaseLock();}
        const bytes=new Uint8Array(size);let offset=0;
        for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}
        return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));
      };
      return await Promise.race([request(),timeout]);
    } catch(_) {throw new Error('rpc_unavailable');}
    finally {clearTimeout(timer);signal?.removeEventListener('abort',cancel);}
  }
  return {
    listHomes:(after,limit,signal)=>rpc('notification_home_page',{p_after:after,p_limit:limit},signal),
    syncHome:(home,signal)=>rpc('sync_home_notifications',{p_home:home},signal),
    lease:signal=>{
      if(typeof send!=='function') throw new Error('provider_not_configured');
      return rpc('lease_notification',{},signal);
    },
    begin:(id,lease,signal)=>rpc('begin_notification_send',{p_id:id,p_lease:lease},signal),
    finish:(id,lease,result,providerId,signal)=>rpc('finish_notification_send',{
      p_id:id,p_lease:lease,p_result:result,p_provider_id:providerId},signal),
    // Encrypted device envelopes for an attempt in `sending` with a live lease.
    resolveDevices:(id,lease,signal)=>rpc('resolve_notification_devices',{p_id:id,p_lease:lease},signal),
    retireDevice:(id,lease,device,signal)=>rpc('retire_notification_device',{
      p_id:id,p_lease:lease,p_device:device},signal),
    send:message=>{
      if(typeof send!=='function') throw new Error('provider_not_configured');
      return send(message);
    },
  };
}
