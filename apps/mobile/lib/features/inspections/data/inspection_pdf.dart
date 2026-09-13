import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/failure.dart';
import '../../../l10n/inspection_export_text.dart';
import '../../../l10n/inspection_text.dart';
import '../domain/inspection.dart';
import '../domain/inspection_export.dart';

class InspectionPdfFonts {
  const InspectionPdfFonts({required this.regular, required this.bold});
  final ByteData regular;
  final ByteData bold;
}

/// Draws the PDF with the bundled Amiri font (SIL OFL 1.1), which carries the
/// Arabic letter forms the pdf package needs to join letters.
class AssetInspectionPdfRenderer implements InspectionPdfRenderer {
  AssetInspectionPdfRenderer([AssetBundle? bundle])
    : _bundle = bundle ?? rootBundle;

  static const regularAsset = 'assets/fonts/amiri/Amiri-Regular.ttf';
  static const boldAsset = 'assets/fonts/amiri/Amiri-Bold.ttf';

  final AssetBundle _bundle;

  @override
  Future<Uint8List> render(Uint8List exportJson) async {
    final fonts = InspectionPdfFonts(
      regular: await _bundle.load(regularAsset),
      bold: await _bundle.load(boldAsset),
    );
    return _inBackground(exportJson, fonts);
  }

  // Static, so the isolate closure captures only the bytes and fonts.
  static Future<Uint8List> _inBackground(
    Uint8List exportJson,
    InspectionPdfFonts fonts,
  ) => Isolate.run(() => buildInspectionPdf(exportJson, fonts));
}

/// Lays out an export snapshot as a PDF. Only what the snapshot's own selection
/// says was included is drawn, even if extra keys are present.
///
/// Layout rules forced by how pdf 3.13.0 draws right-to-left text:
/// - numbers, dates, readings and identifiers never share a line of Arabic
///   text; they are separate left-to-right text beside their label, because
///   inside Arabic text the package reorders them («2026-09-10» became
///   «10-09-2026»);
/// - word spacing is widened, because without full shaping Amiri's final
///   letters (ر، و) reach into the following space;
/// - long text (notes) is its own paragraph, so it can continue on the next
///   page.
Future<Uint8List> buildInspectionPdf(
  Uint8List exportJson,
  InspectionPdfFonts fonts,
) async {
  final payload = _decode(exportJson);
  final home = _map(payload['home']);
  final report = _map(payload['report']);
  final selection = _map(payload['selection']);
  final items = [for (final item in payload['items'] as List) _map(item)];
  final notesIncluded = selection['notes'] == true;
  final mediaIncluded = selection['media_manifest'] == true;

  final fontTheme = pw.ThemeData.withFont(
    base: pw.Font.ttf(fonts.regular),
    bold: pw.Font.ttf(fonts.bold),
  );
  final theme = fontTheme.copyWith(
    defaultTextStyle: fontTheme.defaultTextStyle.copyWith(
      fontSize: 11,
      wordSpacing: 1.6,
    ),
  );
  const small = pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);

  final document = pw.Document(
    title: InspectionExportText.pdfLabel,
    creator: InspectionExportText.appName,
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 32),
      textDirection: pw.TextDirection.rtl,
      theme: theme,
      maxPages: 1000,
      header: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: _p(
          '${InspectionExportText.appName} — ${InspectionExportText.pdfLabel}',
          style: small,
        ),
      ),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            _p(InspectionExportText.pageLabel, style: small),
            pw.SizedBox(width: 4),
            _ltr('${context.pageNumber} / ${context.pagesCount}', style: small),
          ],
        ),
      ),
      build: (context) => [
        _p(
          InspectionExportText.pdfLabel,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey600, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _p(InspectionText.documentaryNotice),
              if (payload['notice'] case final String notice) _p(notice),
            ],
          ),
        ),

        _heading(InspectionExportText.reportDetails),
        _field(InspectionExportText.home, _text(home['name'])),
        _field(
          InspectionExportText.reportKind,
          _kind(InspectionKind.fromCode(report['kind'])),
        ),
        _field(
          InspectionExportText.reportState,
          report['state'] == 'finalized'
              ? InspectionText.stateFinalized
              : InspectionText.stateUnknown,
        ),
        _data(InspectionExportText.revision, report['revision']),
        _time(InspectionExportText.createdAt, report['created_at']),
        _time(InspectionExportText.finalizedAt, report['server_finalized_at']),
        _data(InspectionExportText.homeTimezone, home['timezone']),
        _p(InspectionExportText.timesInUtc, style: small),
        _code(InspectionExportText.reportId, _text(report['id'])),
        if (report['corrects_report_id'] case final String corrected)
          _code(InspectionExportText.correctsReport, corrected),

        _heading(InspectionText.readings),
        // Readings stay the exact strings the server stored; never re-parsed.
        _data(
          InspectionText.electricity,
          report['electricity_reading_kwh'],
          unit: 'kWh',
        ),
        _data(InspectionText.water, report['water_reading_m3'], unit: 'm³'),
        _data(InspectionText.keysCount, report['keys_count']),
        _data(InspectionText.remotesCount, report['remotes_count']),
        if (notesIncluded)
          ..._paragraph(
            InspectionText.notes,
            _text(report['notes'], empty: InspectionExportText.noNotes),
          ),

        _heading(InspectionExportText.scope),
        _data(InspectionExportText.includedItems, items.length),
        _data(InspectionExportText.omittedItems, payload['omitted_items']),
        _data(
          InspectionExportText.notInspectedItems,
          payload['not_inspected_items'],
        ),
        _p(
          notesIncluded
              ? InspectionExportText.notesIncluded
              : InspectionExportText.notesExcluded,
        ),
        _p(
          mediaIncluded
              ? InspectionExportText.mediaIncluded
              : InspectionExportText.mediaExcluded,
        ),
        _p(InspectionExportText.filesNotIncluded),
        _time(InspectionExportText.exportedAt, payload['exported_at']),

        _heading(InspectionText.items),
        for (final (index, item) in items.indexed) ...[
          if (index > 0) pw.Divider(color: PdfColors.grey400, height: 12),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _ltr('${index + 1}', style: bold),
              pw.SizedBox(width: 6),
              pw.Flexible(child: _p(_itemTitle(item), style: bold)),
            ],
          ),
          _field(
            InspectionText.condition,
            _condition(ItemCondition.fromCode(item['condition'])),
          ),
          _data(InspectionExportText.photoCount, item['photo_count']),
          if (notesIncluded)
            ..._paragraph(
              InspectionText.itemNotes,
              _text(item['notes'], empty: InspectionExportText.noNotes),
            ),
          if (mediaIncluded) ..._photos(item['media_manifest']),
        ],
      ],
    ),
  );

  final Uint8List bytes;
  try {
    bytes = await document.save();
  } on PdfTooBigPageException {
    throw const AppFailure(FailureCode.invalidInput);
  }
  if (bytes.length > InspectionExportFormat.pdf.maxBytes) {
    throw const AppFailure(FailureCode.invalidInput);
  }
  return bytes;
}

Map<String, Object?> _decode(Uint8List bytes) {
  try {
    final data = jsonDecode(utf8.decode(bytes));
    if (data is Map<String, Object?> &&
        data['schema'] == 'baity.inspection-export' &&
        data['version'] == 1 &&
        data['items'] is List &&
        (data['items'] as List).isNotEmpty) {
      return data;
    }
  } on FormatException {
    // Falls through to the refusal below.
  }
  throw const AppFailure(FailureCode.unavailable);
}

Map<String, Object?> _map(Object? value) => value is Map<String, Object?>
    ? value
    : throw const AppFailure(FailureCode.unavailable);

String _text(Object? value, {String empty = InspectionText.notRecorded}) =>
    switch (value) {
      final String text when text.trim().isNotEmpty => text,
      final int number => '$number',
      _ => empty,
    };

String? _utc(Object? value) {
  final parsed = value is String ? DateTime.tryParse(value) : null;
  if (parsed == null) return null;
  final t = parsed.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)} UTC';
}

String _itemTitle(Map<String, Object?> item) {
  final room = _text(item['room_name']);
  final asset = item['asset_name'];
  return asset is String && asset.isNotEmpty ? '$room · $asset' : room;
}

String _kind(InspectionKind kind) => switch (kind) {
  InspectionKind.moveIn => InspectionText.kindMoveIn,
  InspectionKind.moveOut => InspectionText.kindMoveOut,
  InspectionKind.periodic => InspectionText.kindPeriodic,
  InspectionKind.unknown => InspectionText.kindUnknown,
};

String _condition(ItemCondition condition) => switch (condition) {
  ItemCondition.good => InspectionText.conditionGood,
  ItemCondition.minorDamage => InspectionText.conditionMinorDamage,
  ItemCondition.majorDamage => InspectionText.conditionMajorDamage,
  ItemCondition.notInspected => InspectionText.conditionNotInspected,
  ItemCondition.unknown => InspectionText.conditionUnknown,
};

List<pw.Widget> _photos(Object? manifest) {
  final photos = manifest is List ? manifest : const [];
  if (photos.isEmpty) return [_p(InspectionExportText.noPhotos)];
  return [
    for (final raw in photos)
      if (raw is Map<String, Object?>) ...[
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: _p('• ${_text(raw['title'])}'),
        ),
        _time(InspectionExportText.photoReceived, raw['server_received_at']),
        _code(InspectionExportText.photoFingerprint, _text(raw['sha256'])),
      ],
  ];
}

/// bidi 2.0.13, which pdf 3.13.0 uses for right-to-left text, throws a
/// RangeError when a paragraph starts with a hamza or madda letter followed by
/// a diacritic («أُغلق», «إِ»). A right-to-left mark at each paragraph start
/// keeps it off that path; bidi strips the mark before drawing, so the text on
/// the page is unchanged.
final _paragraphSeparator = RegExp('[\\n\\r\\u0085\\u2029\\u001C-\\u001E]');

String bidiSafe(String text) =>
    '‏${text.replaceAllMapped(_paragraphSeparator, (m) => '${m[0]}‏')}';

/// All right-to-left text in the PDF goes through here.
pw.Widget _p(String text, {pw.TextStyle? style, pw.TextAlign? align}) =>
    pw.Text(bidiSafe(text), style: style, textAlign: align);

/// Numbers, dates and identifiers: always their own left-to-right text.
pw.Widget _ltr(String text, {pw.TextStyle? style}) => pw.Text(
  text,
  textDirection: pw.TextDirection.ltr,
  style: const pw.TextStyle(wordSpacing: 1).merge(style),
);

pw.Widget _heading(String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 14, bottom: 4),
  child: _p(
    text,
    style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
  ),
);

pw.Widget _row(String label, pw.Widget value) => pw.Padding(
  padding: const pw.EdgeInsets.only(bottom: 2),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      _p('$label:'),
      pw.SizedBox(width: 5),
      pw.Flexible(child: value),
    ],
  ),
);

/// A short Arabic value beside its label.
pw.Widget _field(String label, String value) => _row(label, _p(value));

/// A number or code beside its label, drawn left-to-right.
pw.Widget _data(String label, Object? value, {String? unit}) {
  final text = switch (value) {
    final String s when s.trim().isNotEmpty => s,
    final int n => '$n',
    _ => null,
  };
  return _row(
    label,
    text == null
        ? _p(InspectionText.notRecorded)
        : _ltr(unit == null ? text : '$text $unit'),
  );
}

pw.Widget _time(String label, Object? value) {
  final time = _utc(value);
  return _row(
    label,
    time == null ? _p(InspectionText.notRecorded) : _ltr(time),
  );
}

/// Long text under its label, as page-spanning paragraphs.
List<pw.Widget> _paragraph(String label, String text) => [
  _p('$label:'),
  pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: _p(text)),
];

/// Identifiers and fingerprints are left-to-right and must read exactly, so
/// they sit on their own line instead of inside Arabic text.
pw.Widget _code(String label, String value) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    _p('$label:'),
    pw.Text(
      value,
      textDirection: pw.TextDirection.ltr,
      textAlign: pw.TextAlign.right,
      style: const pw.TextStyle(fontSize: 9),
    ),
  ],
);
