import 'dart:convert';
import 'dart:typed_data';

import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_picker_fake.dart';

void main() {
  test('the type comes from the bytes, not from the file name', () {
    expect(sniffDocumentType(jpegWithMetadata()), DocumentMime.jpeg);
    expect(sniffDocumentType(pngWithMetadata()), DocumentMime.png);
    expect(sniffDocumentType(pdfBytes()), DocumentMime.pdf);
    expect(
      sniffDocumentType(Uint8List.fromList(ascii.encode('<html>'))),
      isNull,
    );
    expect(sniffDocumentType(Uint8List(0)), isNull);
  });

  test(
    'a JPEG loses its GPS position and comment, and keeps its image data',
    () {
      final original = jpegWithMetadata();
      final cleared = stripJpegMetadata(original);

      expect(
        containsAscii(original, 'GPSLatitude'),
        isTrue,
        reason: 'positive control',
      );
      expect(containsAscii(cleared, 'GPSLatitude'), isFalse);
      expect(containsAscii(cleared, 'secret comment'), isFalse);
      expect(
        containsAscii(cleared, 'JFIF'),
        isTrue,
        reason: 'non-metadata segments stay',
      );
      expect(cleared.sublist(0, 2), [0xFF, 0xD8]);
      expect(cleared.sublist(cleared.length - 2), [0xFF, 0xD9]);
      final scanAt = cleared.length - 2 - jpegScanBytes.length;
      expect(cleared.sublist(scanAt, cleared.length - 2), jpegScanBytes);
      expect(sniffDocumentType(cleared), DocumentMime.jpeg);
    },
  );

  test('a PNG loses its text and EXIF chunks, and keeps its image chunks', () {
    final original = pngWithMetadata();
    final cleared = stripPngMetadata(original);

    expect(
      containsAscii(original, 'Owner Name'),
      isTrue,
      reason: 'positive control',
    );
    expect(containsAscii(cleared, 'Owner Name'), isFalse);
    expect(containsAscii(cleared, 'GPSLatitude'), isFalse);
    for (final kept in ['IHDR', 'IDAT', 'IEND']) {
      expect(containsAscii(cleared, kept), isTrue, reason: kept);
    }
  });

  test('a file that cannot be walked is refused, never uploaded uncleared', () {
    final truncated = Uint8List.fromList([
      0xFF,
      0xD8,
      0xFF,
      0xE1,
      0x7F,
      0xFF,
      1,
      2,
    ]);
    expect(prepareDocument(truncated).problem, DocumentProblem.damaged);

    final noEnd = pngWithMetadata();
    final withoutIend = Uint8List.sublistView(noEnd, 0, noEnd.length - 12);
    expect(prepareDocument(withoutIend).problem, DocumentProblem.damaged);
  });

  test(
    'size limits follow the server: 20 MB for a PDF, 15 MB for an image',
    () {
      final bigPdf = Uint8List(maxPdfBytes + 1)..setAll(0, pdfBytes());
      expect(prepareDocument(bigPdf).problem, DocumentProblem.tooLarge);

      final bigImage = Uint8List.fromList([
        0xFF,
        0xD8,
        0xFF,
        0xDA,
        0x00,
        0x02,
        ...List.filled(maxImageBytes, 0),
        0xFF,
        0xD9,
      ]);
      expect(prepareDocument(bigImage).problem, DocumentProblem.tooLarge);

      final okPdf = prepareDocument(pdfBytes()).document!;
      expect(okPdf.mime, DocumentMime.pdf);
      expect(
        okPdf.metadataCleared,
        isFalse,
        reason: 'a PDF is uploaded as it is',
      );
    },
  );

  test('an empty or unknown file is named for what it is', () {
    expect(prepareDocument(Uint8List(0)).problem, DocumentProblem.empty);
    expect(
      prepareDocument(Uint8List.fromList(ascii.encode('plain text'))).problem,
      DocumentProblem.unsupportedType,
    );
  });

  test('a suggested title drops the extension and stays within the limit', () {
    expect(suggestedTitle('فاتورة المكيف.jpg'), 'فاتورة المكيف');
    expect(suggestedTitle('ضمان'), 'ضمان');
    expect(suggestedTitle('.hidden'), '.hidden');
    expect(suggestedTitle('${'أ' * 130}.pdf').runes.length, 120);
  });
}
