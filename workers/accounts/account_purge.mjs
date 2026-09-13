/** Server-only purge of accounts past their 30-day deletion grace period.
 * The database decides each step (prepare_account_purge); the Auth user is
 * deleted through the Auth admin API, which removes the profile and every row
 * that references it. Only counts leave this module — never user ids.
 */
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export async function runAccountPurge(ports, {limit = 20} = {}) {
  const due = await ports.dueAccounts(limit);
  if (!Array.isArray(due)) throw new Error('purge_unavailable');
  const counts = {deleted: 0, waiting_for_homes: 0, blocked: 0, not_due: 0, gone: 0, failed: 0};
  for (const id of due) {
    if (typeof id !== 'string' || !UUID.test(id)) {
      counts.failed++;
      continue;
    }
    try {
      const step = await ports.preparePurge(id);
      if (step === 'ready') {
        await ports.deleteAuthUser(id);
        counts.deleted++;
      } else if (Object.hasOwn(counts, step) && step !== 'deleted' && step !== 'failed') {
        counts[step]++;
      } else {
        counts.failed++;
      }
    } catch (_) {
      counts.failed++;
    }
  }
  return counts;
}

export function createAccountPurgePorts({url, secretKey, fetchImpl = fetch, timeoutMs = 10000}) {
  let base;
  try {
    base = new URL(url);
  } catch (_) {
    throw new Error('invalid_server_configuration');
  }
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(base.hostname);
  if ((base.protocol !== 'https:' && !(base.protocol === 'http:' && local)) || base.username || base.password
    || base.search || base.hash || base.pathname !== '/' || typeof secretKey !== 'string' || !secretKey.trim()
    || secretKey.startsWith('sb_publishable_') || !Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 30000) {
    throw new Error('invalid_server_configuration');
  }

  // New secret keys go on the apikey header only; legacy service_role JWTs on both.
  const headers = (json) => {
    const h = {apikey: secretKey};
    if (json) h['Content-Type'] = 'application/json';
    if (!secretKey.startsWith('sb_secret_')) h.Authorization = `Bearer ${secretKey}`;
    return h;
  };

  async function send(path, init) {
    const abort = new AbortController();
    const timer = setTimeout(() => abort.abort(), timeoutMs);
    try {
      const response = await fetchImpl(new URL(path, base), {...init, signal: abort.signal, redirect: 'error'});
      const text = await response.text();
      if (text.length > 65536) throw new Error('purge_unavailable');
      return {status: response.status, text};
    } finally {
      clearTimeout(timer);
    }
  }

  async function rpc(name, params) {
    const {status, text} = await send(`rest/v1/rpc/${name}`, {
      method: 'POST', headers: headers(true), body: JSON.stringify(params),
    });
    if (status !== 200) throw new Error('purge_unavailable');
    return JSON.parse(text);
  }

  return {
    dueAccounts: (limit) => rpc('due_account_deletions', {p_limit: limit}),
    preparePurge: (id) => rpc('prepare_account_purge', {p_user: id}),
    async deleteAuthUser(id) {
      if (!UUID.test(id)) throw new Error('purge_unavailable');
      const {status} = await send(`auth/v1/admin/users/${id}`, {method: 'DELETE', headers: headers(false)});
      // 404: already gone, which is the outcome we wanted.
      if (status !== 200 && status !== 404) throw new Error('purge_unavailable');
    },
  };
}
