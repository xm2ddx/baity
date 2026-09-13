import 'dart:convert';
import 'dart:typed_data';

import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:bayti/features/documents/domain/document_picker.dart';

class FakeDocumentPicker implements DocumentPicker {
  ChosenFile? next;
  Object? failure;
  final requested = <PickSource>[];

  @override
  Future<ChosenFile?> pick(PickSource source) async {
    requested.add(source);
    final pending = failure;
    if (pending != null) {
      failure = null;
      throw pending;
    }
    return next;
  }
}

List<int> _segment(int marker, List<int> payload) => [
  0xFF,
  marker,
  (payload.length + 2) >> 8,
  (payload.length + 2) & 0xFF,
  ...payload,
];

/// The scan data of [jpegWithMetadata], so a test can prove it survives intact.
const jpegScanBytes = [0x11, 0x22, 0xFF, 0x00, 0x33];

/// A structurally valid JPEG carrying a GPS position in EXIF and a comment.
Uint8List jpegWithMetadata() => Uint8List.fromList([
  0xFF,
  0xD8,
  ..._segment(0xE0, [...ascii.encode('JFIF'), 0, 1, 2, 0, 0, 1, 0, 1, 0, 0]),
  ..._segment(0xE1, [
    ...ascii.encode('Exif'),
    0,
    0,
    ...ascii.encode('GPSLatitude=24.7136'),
  ]),
  ..._segment(0xFE, ascii.encode('secret comment')),
  ..._segment(0xDB, [0x00, 0x01, 0x02]),
  ..._segment(0xDA, [0x01, 0x02]),
  ...jpegScanBytes,
  0xFF,
  0xD9,
]);

List<int> _chunk(String type, List<int> data) => [
  (data.length >> 24) & 0xFF,
  (data.length >> 16) & 0xFF,
  (data.length >> 8) & 0xFF,
  data.length & 0xFF,
  ...ascii.encode(type),
  ...data,
  0,
  0,
  0,
  0,
];

/// A structurally valid PNG carrying an author text chunk and EXIF.
Uint8List pngWithMetadata() => Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  ..._chunk('IHDR', List.filled(13, 1)),
  ..._chunk('tEXt', [
    ...ascii.encode('Author'),
    0,
    ...ascii.encode('Owner Name'),
  ]),
  ..._chunk('eXIf', ascii.encode('GPSLatitude=24.7136')),
  ..._chunk('IDAT', [7, 8, 9]),
  ..._chunk('IEND', const []),
]);

Uint8List pdfBytes() =>
    Uint8List.fromList(ascii.encode('%PDF-1.7\n1 0 obj\n<<>>\nendobj\n%%EOF'));

bool containsAscii(Uint8List bytes, String text) =>
    latin1.decode(bytes, allowInvalid: true).contains(text);
