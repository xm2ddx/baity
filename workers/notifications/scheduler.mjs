export const isCursor=value=>typeof value==='string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(value);

/** One bounded sweep, resumable after the last successfully synced home.
 * A null cursor in a complete result starts the next sweep from the beginning.
 * New homes inserted before the cursor are picked up on that next sweep.
 */
export async function runReminderSweep(ports,{after=null,pageSize=100,maxPages=20,timeoutMs=30000}={}) {
  if((after!==null&&!isCursor(after)) || !Number.isInteger(pageSize)||pageSize<1||pageSize>200
    ||!Number.isInteger(maxPages)||maxPages<1||maxPages>1000
    ||!Number.isInteger(timeoutMs)||timeoutMs<1||timeoutMs>60000) throw new Error('invalid_sweep_options');
  let cursor=after,homes=0,pages=0,timer;
  const abort=new AbortController();
  const expired=new Promise((_,reject)=>{
    timer=setTimeout(()=>{abort.abort();reject(new Error('sweep_timeout'));},timeoutMs);
  });
  const bounded=promise=>Promise.race([promise,expired]);
  try {
    for(;pages<maxPages;pages++) {
      const ids=await bounded(ports.listHomes(cursor,pageSize,abort.signal));
      if(!Array.isArray(ids)||ids.length>pageSize) throw new Error('invalid_page');
      let previous=cursor;
      for(const id of ids) {
        if(!isCursor(id)||(previous!==null && id<=previous)) throw new Error('invalid_page');
        previous=id;
      }
      for(const id of ids) {
        const count=await bounded(ports.syncHome(id,abort.signal));
        if(!Number.isSafeInteger(count)||count<0) throw new Error('invalid_sync_response');
        cursor=id;homes++;
      }
      if(ids.length<pageSize) return {status:'complete',cursor:null,homes,pages:pages+1};
    }
    return {status:'partial',cursor,homes,pages};
  } catch(_) {
    // Keep the last acknowledged cursor; a timed-out sync is safe to repeat.
    return {status:'failed',cursor,homes,pages};
  } finally {clearTimeout(timer);}
}
