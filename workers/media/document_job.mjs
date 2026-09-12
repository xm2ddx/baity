import {digest,readBounded} from '../../supabase/functions/documents-gateway/handler.mjs';

/** One bounded unit of work. The production runner must provide an isolated
 * decoder+malware verifier. Missing/unavailable verification never marks ready.
 * No key or content is logged or placed in a job payload.
 */
export async function runDocumentJob(ports, kind, {timeoutMs = 20000} = {}) {
  const abort = new AbortController();
  const timer = setTimeout(() => abort.abort(), timeoutMs);
  let abortListener;
  const aborted = new Promise((_, reject) => {
    abortListener = () => reject(new Error('job_timeout'));
    abort.signal.addEventListener('abort', abortListener, {once: true});
  });
  const bounded = promise => Promise.race([promise, aborted]);
  try {
    const job = await bounded(ports.lease(kind, abort.signal));
    if (!job) return 'idle';
    if (kind === 'purge_document') {
      await bounded(ports.remove(job, abort.signal));
      // An outage is not absence. exists() must throw on anything but a
      // successful existence check or a confirmed Storage 404.
      if (await bounded(ports.exists(job, abort.signal))) throw new Error('purge_not_confirmed');
      await bounded(ports.completePurge(job, abort.signal));
      return 'purged';
    }
    if (kind !== 'scan_document') throw new Error('invalid_job_kind');
    const source = await bounded(ports.read(job, abort.signal));
    const bytes = await readBounded(source,job.bytes,abort.signal);
    if (bytes.byteLength !== job.bytes || await digest(bytes) !== job.sha256) {
      throw new Error('content_mismatch');
    }
    const report = await bounded(ports.verify(bytes, abort.signal));
    // The parser cannot self-assert clean on scanner outage, stale definitions,
    // active PDF payloads, encrypted files or retained sensitive image metadata.
    const clean = report?.verdict === 'clean' && report.decoded === true && report.malware === 'clean'
      && report.activeContent === false && report.sensitiveMetadata === false
      && Number.isFinite(report.definitionsAgeHours) && report.definitionsAgeHours >= 0 && report.definitionsAgeHours <= 24;
    if (!clean && report?.verdict !== 'rejected') throw new Error('verification_unavailable');
    // Recompute using the bytes we actually read, not a hash supplied by a parser.
    await bounded(ports.completeScan(job, {...report, sha256: job.sha256, bytes: bytes.byteLength}, abort.signal));
    return clean ? 'ready' : 'rejected';
  } finally {
    clearTimeout(timer);
    abort.signal.removeEventListener('abort', abortListener);
  }
}
