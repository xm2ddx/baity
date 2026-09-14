// Structural inspection of an uploaded file, from its bytes only: the type,
// whether it can be walked, image dimensions, PDF page count, and PDF features
// that run code or hide content (JavaScript, auto actions, embedded files,
// encryption). It never renders or executes anything.
//
// Limits, stated plainly: PDF features inside compressed object streams are not
// visible to a text scan. ClamAV, which decompresses PDF streams, is the second
// check on the same bytes (clamd.mjs); a file only becomes ready when both pass.
import {detectDocumentType} from './image_metadata.mjs';

export class UndecodableDocument extends Error {
  constructor(reason = 'undecodable') {
    super(reason);
    this.reason = reason;
  }
}

const SOF_MARKERS = new Set([0xc0, 0xc1, 0xc2, 0xc3, 0xc5, 0xc6, 0xc7, 0xc9, 0xca, 0xcb, 0xcd, 0xce, 0xcf]);
const PDF_ACTIVE = /\/(?:JavaScript|JS|OpenAction|AA|Launch|EmbeddedFile|EmbeddedFiles|RichMedia|XFA|SubmitForm|ImportData|GoToR)\b/;

function checkedImage(mime, width, height) {
  if (!Number.isInteger(width) || !Number.isInteger(height) || width < 1 || height < 1
    || width > 12000 || height > 12000 || width * height > 24000000) {
    throw new UndecodableDocument('image_dimensions');
  }
  return {mime, width, height, pages: 1, encrypted: false, activeContent: false};
}

function inspectPng(bytes) {
  // Signature (8), then the first chunk must be IHDR: length 13, width, height.
  if (bytes.length < 33 || String.fromCharCode(...bytes.subarray(12, 16)) !== 'IHDR') {
    throw new UndecodableDocument();
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(8) !== 13) throw new UndecodableDocument();
  return checkedImage('image/png', view.getUint32(16), view.getUint32(20));
}

function inspectJpeg(bytes) {
  let i = 2;
  while (i < bytes.length) {
    if (bytes[i] !== 0xff) throw new UndecodableDocument();
    let at = i;
    while (at + 1 < bytes.length && bytes[at + 1] === 0xff) at++;
    if (at + 1 >= bytes.length) break;
    const marker = bytes[at + 1];
    if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
      i = at + 2;
      continue;
    }
    // Image data or the end before any frame header: no dimensions to trust.
    if (marker === 0xda || marker === 0xd9) break;
    if (at + 3 >= bytes.length) break;
    const length = (bytes[at + 2] << 8) | bytes[at + 3];
    if (length < 2 || at + 2 + length > bytes.length) break;
    if (SOF_MARKERS.has(marker)) {
      if (length < 8) break;
      const height = (bytes[at + 5] << 8) | bytes[at + 6];
      const width = (bytes[at + 7] << 8) | bytes[at + 8];
      return checkedImage('image/jpeg', width, height);
    }
    i = at + 2 + length;
  }
  throw new UndecodableDocument();
}

function inspectPdf(bytes) {
  const text = new TextDecoder('latin1').decode(bytes);
  if (!text.startsWith('%PDF-') || !/%%EOF\s*$/.test(text.slice(-2048))) {
    throw new UndecodableDocument();
  }
  const leaves = (text.match(/\/Type\s*\/Page(?![A-Za-z])/g) ?? []).length;
  const declared = Math.max(0, ...[...text.matchAll(/\/Count\s+(\d{1,6})/g)].map((m) => Number(m[1])));
  // A page tree hidden in an object stream still renders; 1 is the floor the
  // database accepts, never an invented larger number.
  const pages = leaves || declared || 1;
  if (pages > 100) throw new UndecodableDocument('too_many_pages');
  return {
    mime: 'application/pdf',
    pages,
    width: null,
    height: null,
    encrypted: /\/Encrypt\b/.test(text),
    activeContent: PDF_ACTIVE.test(text),
  };
}

export function inspectDocument(bytes) {
  switch (detectDocumentType(bytes)) {
    case 'image/png': return inspectPng(bytes);
    case 'image/jpeg': return inspectJpeg(bytes);
    case 'application/pdf': return inspectPdf(bytes);
    default: throw new UndecodableDocument('unsupported_type');
  }
}
