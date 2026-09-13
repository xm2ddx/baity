import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/inspections/data/inspection_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

const _hash =
    '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';
const _reportId = '3f1c2d4e-5a6b-4c7d-8e9f-0a1b2c3d4e5f';

// Markers are single Latin words: pdfium reads hyphenated Latin inside Arabic
// lines back in a different order than the page shows.
Map<String, Object?> _payload({
  bool notes = true,
  bool media = true,
  int items = 2,
  String itemNotes = 'NOTEITEM شق صغير في الزاوية',
}) => {
  'schema': 'baity.inspection-export',
  'version': 1,
  'label': 'تقرير توثيقي من التطبيق',
  'notice': 'وقت الاستلام والإغلاق لا يثبت وقت التقاط الصورة أو سبب الضرر. هذه نسخة مختارة وليست حكمًا على المسؤولية.',
  'home': {'name': 'فيلا الرياض', 'timezone': 'Asia/Riyadh'},
  'report': {
    'id': _reportId,
    'kind': 'move_in',
    'state': 'finalized',
    'revision': 7,
    'created_at': '2026-09-10T08:30:00+00:00',
    'server_finalized_at': '2026-09-13T18:05:42.123456+00:00',
    'corrects_report_id': null,
    'electricity_reading_kwh': '1234.500',
    'water_reading_m3': '87.250',
    'keys_count': 3,
    'remotes_count': 1,
    // Present on purpose even when not selected: the selection decides.
    'notes': 'NOTEREPORT ملاحظات عامة عن المنزل',
  },
  'selection': {
    'items': ['i1', 'i2'],
    'notes': notes,
    'media_manifest': media,
  },
  'exported_at': '2026-09-13T19:00:00+00:00',
  'items': [
    for (var i = 0; i < items; i++)
      {
        'id': 'item-$i',
        'room_name': i.isEven ? 'المطبخ' : 'غرفة النوم الرئيسية',
        'asset_name': i.isEven ? 'مكيف سبليت' : null,
        'condition': i.isEven ? 'minor_damage' : 'not_inspected',
        'photo_count': i.isEven ? 1 : 0,
        'notes': itemNotes,
        'media_manifest': i.isEven
            ? [
                {
                  'id': 'm1',
                  'document_id': 'd1',
                  'title': 'صورة معاينة',
                  'sha256': _hash,
                  'server_received_at': '2026-09-12T10:00:00+00:00',
                  'content_included': false,
                },
              ]
            : [],
      },
  ],
  'omitted_items': 4,
  'not_inspected_items': 1,
  'photo_files_included': false,
  'creator_identity_included': false,
};

Uint8List _bytes(Map<String, Object?> payload) =>
    Uint8List.fromList(utf8.encode(jsonEncode(payload)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory cache;
  setUpAll(() async {
    cache = await Directory.systemTemp.createTemp('baity-pdf-export-test-');
    Pdfrx.cacheDirectoryPath = cache.path;
    await pdfrxFlutterInitialize();
  });
  tearDownAll(() async => cache.delete(recursive: true));

  final renderer = AssetInspectionPdfRenderer();

  /// Opens the PDF with pdfium, a separate engine, and reads each page's text.
  /// Set BAYTI_PDF_PREVIEW_DIR to also keep page images and text for review.
  Future<List<String>> readPages(Uint8List pdf, {String? previewName}) async {
    final document = await PdfDocument.openData(pdf);
    try {
      final preview = Platform.environment['BAYTI_PDF_PREVIEW_DIR'];
      final pages = [
        for (final page in document.pages) (await page.loadText())!.fullText,
      ];
      if (preview != null && previewName != null) {
        for (final (index, page) in document.pages.indexed) {
          await _writePreview(page, '$preview/$previewName-${index + 1}.png');
        }
        await File('$preview/$previewName.txt')
            .writeAsString(pages.join('\n=== page ===\n'));
      }
      return pages;
    } finally {
      await document.dispose();
    }
  }

  test(
    'Arabic, dates, readings and fingerprints read back exactly as exported',
    () async {
      final pdf = await renderer.render(_bytes(_payload()));
      expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');

      final text = (await readPages(pdf, previewName: 'full')).join('\n');
      expect(text, contains(_reportId));
      expect(text, contains(_hash));
      expect(text, contains('1234.500'));
      expect(text, contains('87.250'));
      expect(text, contains('فيلا الرياض'));
      // Word spacing survives the font's long final letters.
      expect(text, contains('تقرير توثيقي'));
      // Dates are drawn left-to-right, never reordered into «13-09-2026».
      expect(text, contains('2026-09-13'));
      expect(text, contains('18:05'));
      expect(text, isNot(contains('13-09-2026')));
    },
  );

  test(
    'notes and photo records are drawn only when the export selected them',
    () async {
      final included = (await readPages(
        await renderer.render(_bytes(_payload())),
      )).join();
      expect(included, contains('NOTEITEM'));
      expect(included, contains('NOTEREPORT'));
      expect(included, contains(_hash));

      final excluded = (await readPages(
        await renderer.render(_bytes(_payload(notes: false, media: false))),
        previewName: 'excluded',
      )).join();
      expect(excluded, isNot(contains('NOTEITEM')));
      expect(excluded, isNot(contains('NOTEREPORT')));
      expect(excluded, isNot(contains(_hash)));
      expect(excluded, contains(_reportId));
    },
  );

  test(
    'text starting with a hamza letter and a diacritic still renders',
    () async {
      // bidi 2.0.13 throws on this at a paragraph start; see bidiSafe.
      final payload = _payload(itemNotes: 'أُغلق الباب\nإِصلاح NOTEITEM');
      final item = (payload['items'] as List).first as Map<String, Object?>;
      item['room_name'] = 'آَخر غرفة';
      final text = (await readPages(
        await renderer.render(_bytes(payload)),
        previewName: 'diacritics',
      )).join();
      expect(text, contains('NOTEITEM'));
      expect(text, isNot(contains('‏')));
    },
  );

  test('the paragraph guard never changes what is drawn', () {
    expect(bidiSafe('نص'), '‏نص');
    expect(bidiSafe('\nأُ\r\nب'), '‏\n‏أُ\r‏\n‏ب');
  });

  test(
    'random Arabic with diacritics and line breaks never breaks rendering',
    () async {
      final random = Random(20260913);
      const letters = 'أإآؤئابتثجحخدذرزسشصضطظعغفقكلمنهويةى';
      const marks = ['َ', 'ُ', 'ِ', 'ّ', 'ْ', 'ً', 'ٰ'];
      const other = [' ', '\n', '\r\n', '(', ':', '1', '-', 'A', '.'];
      String sample() => List.generate(1 + random.nextInt(24), (_) {
        final roll = random.nextInt(10);
        if (roll < 6) return letters[random.nextInt(letters.length)];
        if (roll < 8) return marks[random.nextInt(marks.length)];
        return other[random.nextInt(other.length)];
      }).join();

      final payload = _payload(items: 150);
      for (final item in payload['items'] as List) {
        (item as Map<String, Object?>)['notes'] = sample();
        item['room_name'] = sample().replaceAll(RegExp('[\r\n]'), ' ');
      }
      final pdf = await renderer.render(_bytes(payload));
      expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
    },
  );

  test('a long report flows across pages instead of failing', () async {
    final pdf = await renderer.render(
      _bytes(
        _payload(items: 60, itemNotes: 'NOTEITEM ${'ملاحظة طويلة ' * 150}'),
      ),
    );
    final pages = await readPages(pdf);
    expect(pages.length, greaterThan(5));
  });

  test('anything that is not an inspection export is refused', () async {
    for (final bad in [
      utf8.encode('not json'),
      _bytes({..._payload(), 'schema': 'other'}),
      _bytes({..._payload(), 'version': 2}),
      _bytes({..._payload(), 'items': []}),
    ]) {
      await expectLater(
        renderer.render(Uint8List.fromList(bad)),
        throwsA(isA<AppFailure>()),
      );
    }
  });
}

Future<void> _writePreview(PdfPage page, String path) async {
  final image = (await page.render(
    fullWidth: page.width * 2,
    fullHeight: page.height * 2,
    width: (page.width * 2).round(),
    height: (page.height * 2).round(),
    backgroundColor: 0xffffffff,
  ))!;
  try {
    final rgba = Uint8List.fromList(image.pixels);
    for (var i = 0; i < rgba.length; i += 4) {
      final b = rgba[i];
      rgba[i] = rgba[i + 2];
      rgba[i + 2] = b;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: image.width,
      height: image.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final frame = await (await descriptor.instantiateCodec()).getNextFrame();
    final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    await File(path).writeAsBytes(png!.buffer.asUint8List());
  } finally {
    image.dispose();
  }
}
