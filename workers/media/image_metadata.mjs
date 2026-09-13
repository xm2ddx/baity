// Server-side check for image metadata that can place a home on a map or name
// a person: EXIF (GPS lives there), XMP, IPTC and comments in JPEG; EXIF, text
// and time chunks in PNG.
//
// The app already removes these before upload
// (apps/mobile/lib/features/documents/domain/document_file.dart). This is the
// second layer, for any client that did not. It detects and rejects; it never
// rewrites a file, because the gateway's hash of what was received is evidence
// and a silently altered original would no longer match it.

const PNG_SIGNATURE = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const PNG_METADATA_CHUNKS = new Set(['eXIf', 'tEXt', 'iTXt', 'zTXt', 'tIME']);
const XMP_HEADER = 'http://ns.adobe.com/xap/1.0/';

/** The file cannot be walked, so it cannot be shown to be free of metadata. */
export class ImageStructureError extends Error {
  constructor() {
    super('image_structure');
  }
}

function startsWith(bytes, offset, values) {
  if (offset + values.length > bytes.length) return false;
  for (let k = 0; k < values.length; k++) {
    if (bytes[offset + k] !== values[k]) return false;
  }
  return true;
}

const ascii = text => [...text].map(character => character.charCodeAt(0));

/** Reads the type from the bytes, never from a name or a claimed MIME type. */
export function detectDocumentType(bytes) {
  if (startsWith(bytes, 0, [0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (startsWith(bytes, 0, PNG_SIGNATURE)) return 'image/png';
  if (startsWith(bytes, 0, ascii('%PDF-'))) return 'application/pdf';
  return null;
}

function jpegFindings(bytes) {
  const findings = new Set();
  let i = 2;
  while (i < bytes.length) {
    if (bytes[i] !== 0xff) throw new ImageStructureError();
    let at = i;
    while (at + 1 < bytes.length && bytes[at + 1] === 0xff) at++;
    if (at + 1 >= bytes.length) throw new ImageStructureError();
    const marker = bytes[at + 1];
    if (marker === 0xd9) return [...findings];
    if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
      i = at + 2;
      continue;
    }
    if (at + 3 >= bytes.length) throw new ImageStructureError();
    const length = (bytes[at + 2] << 8) | bytes[at + 3];
    const end = at + 2 + length;
    if (length < 2 || end > bytes.length) throw new ImageStructureError();
    // Start of scan: compressed image data follows, and metadata segments do not.
    if (marker === 0xda) return [...findings];
    if (marker === 0xe1) {
      if (startsWith(bytes, at + 4, [...ascii('Exif'), 0, 0])) findings.add('jpeg:exif');
      else if (startsWith(bytes, at + 4, ascii(XMP_HEADER))) findings.add('jpeg:xmp');
      else findings.add('jpeg:app1');
    }
    if (marker === 0xed) findings.add('jpeg:iptc');
    if (marker === 0xfe) findings.add('jpeg:comment');
    i = end;
  }
  throw new ImageStructureError();
}

function pngFindings(bytes) {
  const findings = new Set();
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let i = 8;
  while (i + 12 <= bytes.length) {
    const length = view.getUint32(i);
    const end = i + 12 + length;
    if (end > bytes.length) throw new ImageStructureError();
    const type = String.fromCharCode(...bytes.subarray(i + 4, i + 8));
    if (PNG_METADATA_CHUNKS.has(type)) findings.add(`png:${type}`);
    i = end;
    if (type === 'IEND') return [...findings];
  }
  throw new ImageStructureError();
}

/**
 * Metadata kinds found in an image, sorted. Empty for a clean image and for a
 * PDF (active PDF content is the scanner's job, not this check's).
 * Throws ImageStructureError when an image cannot be walked.
 */
export function findSensitiveImageMetadata(bytes) {
  const type = detectDocumentType(bytes);
  if (type === 'image/jpeg') return jpegFindings(bytes).sort();
  if (type === 'image/png') return pngFindings(bytes).sort();
  return [];
}

/**
 * Wraps the production decoder and malware scanner.
 *
 * A metadata finding, or an image that cannot be walked, is a certain outcome:
 * the document is rejected, and the scanner is not consulted. Leaving it to
 * the worker's "verification unavailable" path would retry the same file
 * forever. When nothing is found, the scanner still decides, and this check
 * only confirms the one field it verified itself.
 */
export function withImageMetadataCheck(scan) {
  return async (bytes, signal) => {
    let findings;
    try {
      findings = findSensitiveImageMetadata(bytes);
    } catch (error) {
      if (error instanceof ImageStructureError) {
        return {verdict: 'rejected', reason: 'image_structure'};
      }
      throw error;
    }
    if (findings.length > 0) {
      return {verdict: 'rejected', reason: 'sensitive_metadata', findings};
    }
    const report = await scan(bytes, signal);
    if (!report || typeof report !== 'object') return report;
    // A scanner that itself reports retained metadata keeps its answer; the
    // worker then refuses to call the file clean.
    return {...report, sensitiveMetadata: report.sensitiveMetadata === true};
  };
}
