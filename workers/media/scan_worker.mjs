/** Server-only document scanning: lease a quarantined upload, read its bytes
 * from private Storage, check structure and metadata, scan with ClamAV, and
 * report the verdict. runDocumentJob re-hashes the bytes and refuses "clean"
 * unless every check passed with fresh signatures. Only counts are printed.
 */
import {runDocumentJob} from './document_job.mjs';
import {inspectDocument, UndecodableDocument} from './document_inspect.mjs';
import {withImageMetadataCheck} from './image_metadata.mjs';
import {createServerTransport} from '../storage/storage_purge.mjs';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const IMAGE_MAX_BYTES = 15 * 1024 * 1024;

/** Certain outcomes return a verdict; a scanner outage throws and the job is
 * retried later, never marked clean. */
export function createVerifier({scanner}) {
  return withImageMetadataCheck(async (bytes, signal) => {
    let document;
    try {
      document = inspectDocument(bytes);
    } catch (error) {
      if (error instanceof UndecodableDocument) return {verdict: 'rejected', reason: error.reason};
      throw error;
    }
    if (document.mime !== 'application/pdf' && bytes.byteLength > IMAGE_MAX_BYTES) {
      return {verdict: 'rejected', reason: 'image_too_large'};
    }
    if (document.encrypted) return {verdict: 'rejected', reason: 'encrypted'};
    if (document.activeContent) return {verdict: 'rejected', reason: 'active_content'};
    const antivirus = await scanner(bytes, signal);
    if (antivirus?.malware === 'infected') return {verdict: 'rejected', reason: 'malware'};
    if (antivirus?.malware !== 'clean') throw new Error('verification_unavailable');
    return {
      verdict: 'clean',
      decoded: true,
      malware: 'clean',
      activeContent: false,
      sensitiveMetadata: false,
      definitionsAgeHours: antivirus.definitionsAgeHours,
      mime: document.mime,
      pages: document.pages,
      width: document.width,
      height: document.height,
    };
  });
}

export function createScanPorts({url, secretKey, verify, fetchImpl = fetch, timeoutMs = 20000}) {
  const {open, rpc} = createServerTransport({url, secretKey, fetchImpl, timeoutMs});
  return {
    lease: (kind, signal) => rpc('lease_document_job', {p_kind: kind}, signal),
    async read(job, signal) {
      if (job?.bucket !== 'bayti-private' || typeof job?.key !== 'string' || !UUID.test(job.key)) {
        throw new Error('invalid_job');
      }
      const {response} = await open(`storage/v1/object/${job.bucket}/${job.key}`, {method: 'GET'}, signal);
      if (response.status !== 200 || !response.body) {
        await response.body?.cancel();
        throw new Error('storage_unavailable');
      }
      return response.body;
    },
    verify,
    completeScan: (job, report, signal) => rpc('complete_document_scan', {
      p_job: job.job,
      p_lease: job.lease,
      p_verdict: report.verdict,
      p_mime: report.verdict === 'clean' ? report.mime : null,
      p_hash: report.sha256,
      p_bytes: report.bytes,
      p_pages: report.verdict === 'clean' ? report.pages : null,
      p_width: report.verdict === 'clean' ? report.width : null,
      p_height: report.verdict === 'clean' ? report.height : null,
    }, signal),
  };
}

export async function runScanBatch(ports, {limit = 20} = {}) {
  const counts = {ready: 0, rejected: 0, failed: 0};
  for (let i = 0; i < limit; i++) {
    try {
      const outcome = await runDocumentJob(ports, 'scan_document');
      if (outcome === 'idle') break;
      counts[outcome === 'ready' ? 'ready' : 'rejected']++;
    } catch (_) {
      counts.failed++;
    }
  }
  return counts;
}
