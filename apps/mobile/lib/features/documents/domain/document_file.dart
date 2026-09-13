import 'dart:typed_data';

/// Everything the app does to a file before it leaves the phone.
///
/// The type is read from the bytes, never from the file name, and images lose
/// their location and camera metadata here: the media worker keeps originals
/// private but does not yet strip them (PRIVACY.md, §11–13), so the phone is
/// the first place a GPS position can be dropped.

/// The only types the server accepts (`request_document_upload`).
enum DocumentMime {
  jpeg('image/jpeg'),
  png('image/png'),
  pdf('application/pdf');

  const DocumentMime(this.code);

  final String code;
}

const maxPdfBytes = 20971520;
const maxImageBytes = 15728640;

/// The consent text version the server records with every upload.
const documentUploadConsent = 'document-upload-v1';

enum DocumentProblem { empty, unsupportedType, tooLarge, damaged }

class ChosenFile {
  const ChosenFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

class PreparedDocument {
  const PreparedDocument({required this.bytes, required this.mime});

  /// What will be uploaded: for images, the bytes after metadata removal.
  final Uint8List bytes;
  final DocumentMime mime;

  /// Images were checked and cleared; a PDF is uploaded as it is.
  bool get metadataCleared => mime != DocumentMime.pdf;
}

/// Raised by a picker when a file is too large to read into memory at all.
class DocumentTooLargeException implements Exception {
  const DocumentTooLargeException();
}

/// The connection failed without an answer from the server, so nobody knows
/// whether the bytes arrived. Distinct from a refusal, which is certain.
class UploadOutcomeUnknown implements Exception {
  const UploadOutcomeUnknown();
}

DocumentMime? sniffDocumentType(Uint8List bytes) {
  bool startsWith(List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0xFF, 0xD8, 0xFF])) return DocumentMime.jpeg;
  if (startsWith(_pngSignature)) return DocumentMime.png;
  if (startsWith(const [0x25, 0x50, 0x44, 0x46, 0x2D])) return DocumentMime.pdf;
  return null;
}

({PreparedDocument? document, DocumentProblem? problem}) prepareDocument(
  Uint8List raw,
) {
  if (raw.isEmpty) return (document: null, problem: DocumentProblem.empty);
  if (raw.length > maxPdfBytes) {
    return (document: null, problem: DocumentProblem.tooLarge);
  }
  final mime = sniffDocumentType(raw);
  if (mime == null) {
    return (document: null, problem: DocumentProblem.unsupportedType);
  }
  try {
    final bytes = switch (mime) {
      DocumentMime.jpeg => stripJpegMetadata(raw),
      DocumentMime.png => stripPngMetadata(raw),
      DocumentMime.pdf => raw,
    };
    final limit = mime == DocumentMime.pdf ? maxPdfBytes : maxImageBytes;
    if (bytes.length > limit) {
      return (document: null, problem: DocumentProblem.tooLarge);
    }
    return (
      document: PreparedDocument(bytes: bytes, mime: mime),
      problem: null,
    );
  } on FormatException {
    // A file that cannot be walked cannot be cleared, so it is not uploaded.
    return (document: null, problem: DocumentProblem.damaged);
  }
}

/// A title from the file name, without its extension. The user sees and can
/// change it before anything is sent.
String suggestedTitle(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final base = (dot > 0 ? fileName.substring(0, dot) : fileName).trim();
  final runes = base.runes.toList();
  return runes.length <= 120 ? base : String.fromCharCodes(runes.take(120));
}

/// Removes APP1 (EXIF, which carries GPS, and XMP), APP13 (IPTC) and comment
/// segments. Everything needed to draw the image is kept byte for byte.
///
/// Known cost: EXIF also holds the orientation flag, so a photo taken sideways
/// may display rotated. That is accepted over uploading a home's location.
Uint8List stripJpegMetadata(Uint8List input) {
  final n = input.length;
  if (n < 4 || input[0] != 0xFF || input[1] != 0xD8) {
    throw const FormatException('not a JPEG');
  }
  final out = BytesBuilder(copy: false)
    ..add(Uint8List.sublistView(input, 0, 2));
  var i = 2;
  while (i < n) {
    if (input[i] != 0xFF) throw const FormatException('marker expected');
    var at = i;
    while (at + 1 < n && input[at + 1] == 0xFF) {
      at++; // fill bytes before a marker
    }
    if (at + 1 >= n) throw const FormatException('truncated marker');
    final marker = input[at + 1];
    if (marker == 0xD9) {
      out.add(Uint8List.sublistView(input, at, at + 2));
      return out.toBytes();
    }
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      out.add(Uint8List.sublistView(input, at, at + 2));
      i = at + 2;
      continue;
    }
    if (at + 3 >= n) throw const FormatException('truncated segment');
    final length = (input[at + 2] << 8) | input[at + 3];
    final end = at + 2 + length;
    if (length < 2 || end > n) throw const FormatException('bad segment');
    if (marker == 0xDA) {
      // Start of scan: the compressed image runs to the end of the file.
      out.add(Uint8List.sublistView(input, at, n));
      return out.toBytes();
    }
    final metadata = marker == 0xE1 || marker == 0xED || marker == 0xFE;
    if (!metadata) out.add(Uint8List.sublistView(input, at, end));
    i = end;
  }
  throw const FormatException('no image data');
}

const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
const _pngMetadataChunks = {'eXIf', 'tEXt', 'iTXt', 'zTXt', 'tIME'};

/// Removes EXIF, text and timestamp chunks. Image chunks are kept byte for byte.
Uint8List stripPngMetadata(Uint8List input) {
  if (input.length < 8) throw const FormatException('not a PNG');
  for (var k = 0; k < 8; k++) {
    if (input[k] != _pngSignature[k]) throw const FormatException('not a PNG');
  }
  final out = BytesBuilder(copy: false)
    ..add(Uint8List.sublistView(input, 0, 8));
  var i = 8;
  while (i + 12 <= input.length) {
    final length = ByteData.sublistView(input, i, i + 4).getUint32(0);
    final end = i + 12 + length;
    if (end > input.length) throw const FormatException('bad chunk');
    final type = String.fromCharCodes(input.sublist(i + 4, i + 8));
    if (!_pngMetadataChunks.contains(type)) {
      out.add(Uint8List.sublistView(input, i, end));
    }
    i = end;
    if (type == 'IEND') return out.toBytes();
  }
  throw const FormatException('no IEND');
}
