/** Server-only storage clean-up, one bounded pass:
 *  1. sweep_document_jobs queues purges for documents of deleting homes and for
 *     abandoned uploads;
 *  2. each purge deletes the object, proves it is gone, then completes;
 *  3. deleting homes whose files are all gone are finished (0033);
 *  4. expired inspection exports are removed.
 * Only counts leave this module: no ids, keys or names are printed.
 */
import {runDocumentJob} from '../media/document_job.mjs';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export async function runStoragePurge(ports, {purgeLimit = 50, homeLimit = 20} = {}) {
  const counts = {swept: 0, purged: 0, homes_finished: 0, exports_purged: 0, failed: 0};
  try {
    counts.swept = Number(await ports.sweep()) || 0;
  } catch (_) {
    counts.failed++;
  }
  for (let i = 0; i < purgeLimit; i++) {
    let outcome;
    try {
      outcome = await runDocumentJob(ports, 'purge_document');
    } catch (_) {
      // The lease expires and the job comes back on a later run.
      counts.failed++;
      continue;
    }
    if (outcome === 'idle') break;
    counts.purged++;
  }
  let due = [];
  try {
    due = await ports.dueHomes(homeLimit);
    if (!Array.isArray(due)) throw new Error('storage_unavailable');
  } catch (_) {
    counts.failed++;
    due = [];
  }
  for (const item of due) {
    if (!item || typeof item.job !== 'string' || !UUID.test(item.job)) {
      counts.failed++;
      continue;
    }
    try {
      await ports.finishHome(item.job);
      counts.homes_finished++;
    } catch (_) {
      counts.failed++;
    }
  }
  try {
    counts.exports_purged = Number(await ports.purgeExports()) || 0;
  } catch (_) {
    counts.failed++;
  }
  try {
    counts.error_reports_purged = Number(await ports.purgeErrorReports()) || 0;
  } catch (_) {
    counts.failed++;
  }
  return counts;
}

export function createStoragePurgePorts({url, secretKey, fetchImpl = fetch, timeoutMs = 10000}) {
  const {send, rpc} = createServerTransport({url, secretKey, fetchImpl, timeoutMs});

  // Both come from SQL; checked again so a malformed privileged row can never
  // turn this worker into a delete-anything client.
  const objectPath = (job) => {
    if (job?.bucket !== 'bayti-private' || typeof job?.key !== 'string' || !UUID.test(job.key)) {
      throw new Error('invalid_job');
    }
    return `storage/v1/object/${job.bucket}/${job.key}`;
  };
  const notFound = (status, text) => status === 404 || (status === 400 && /not.?found/i.test(text));

  return {
    sweep: (signal) => rpc('sweep_document_jobs', {}, signal),
    lease: (kind, signal) => rpc('lease_document_job', {p_kind: kind}, signal),
    async remove(job, signal) {
      const {status, text} = await send(objectPath(job), {method: 'DELETE'}, signal);
      if (status !== 200 && !notFound(status, text)) throw new Error('storage_unavailable');
    },
    // True only on a successful read, false only on a confirmed "not found";
    // anything else throws, because an outage is not absence.
    async exists(job, signal) {
      const {status, text} = await send(objectPath(job), {method: 'GET', headers: {Range: 'bytes=0-0'}}, signal);
      if (status === 200 || status === 206) return true;
      if (notFound(status, text)) return false;
      throw new Error('storage_unavailable');
    },
    completePurge: (job, signal) =>
      rpc('complete_document_purge', {p_job: job.job, p_lease: job.lease}, signal),
    dueHomes: (limit) => rpc('due_home_deletions', {p_limit: limit}),
    finishHome: (job) => rpc('finish_empty_home_deletion', {p_job: job}),
    purgeExports: () => rpc('purge_expired_exports', {}),
    purgeErrorReports: () => rpc('purge_client_error_reports', {}),
  };
}

/** HTTPS-only transport with the secret key on the right header, redirects
 * refused, a timeout and a bounded response. Shared by the storage and scan
 * workers. */
export function createServerTransport({url, secretKey, fetchImpl = fetch, timeoutMs = 10000}) {
  let base;
  try {
    base = new URL(url);
  } catch (_) {
    throw new Error('invalid_server_configuration');
  }
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(base.hostname);
  if ((base.protocol !== 'https:' && !(base.protocol === 'http:' && local)) || base.username || base.password
    || base.search || base.hash || base.pathname !== '/' || typeof secretKey !== 'string' || !secretKey.trim()
    || secretKey.startsWith('sb_publishable_') || !Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 60000) {
    throw new Error('invalid_server_configuration');
  }

  // New secret keys go on the apikey header only; legacy service_role JWTs on both.
  const authHeaders = () => {
    const headers = {apikey: secretKey};
    if (!secretKey.startsWith('sb_secret_')) headers.Authorization = `Bearer ${secretKey}`;
    return headers;
  };

  async function open(path, init, signal) {
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), timeoutMs);
    const onAbort = () => abort.abort();
    signal?.addEventListener('abort', onAbort, {once: true});
    if (signal?.aborted) abort.abort();
    try {
      const response = await fetchImpl(new URL(path, base), {
        ...init,
        headers: {...authHeaders(), ...(init.headers ?? {})},
        signal: abort.signal,
        redirect: 'error',
      });
      return {response, done: () => {
        clearTimeout(timer);
        signal?.removeEventListener('abort', onAbort);
      }};
    } catch (error) {
      clearTimeout(timer);
      signal?.removeEventListener('abort', onAbort);
      throw error;
    }
  }

  async function send(path, init, signal) {
    const {response, done} = await open(path, init, signal);
    try {
      const text = await response.text();
      if (text.length > 65536) throw new Error('server_unavailable');
      return {status: response.status, text};
    } finally {
      done();
    }
  }

  async function rpc(name, params, signal) {
    const {status, text} = await send(`rest/v1/rpc/${name}`, {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify(params),
    }, signal);
    if (status !== 200 && status !== 204) throw new Error('server_unavailable');
    return text ? JSON.parse(text) : null;
  }

  return {open, send, rpc};
}
