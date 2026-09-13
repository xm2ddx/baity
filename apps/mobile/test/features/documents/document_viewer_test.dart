import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/domain/document_content.dart';
import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:bayti/features/documents/presentation/document_viewer_page.dart';
import 'package:bayti/features/documents/presentation/pdf_document_preview.dart';
import 'package:bayti/l10n/document_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../support/pump.dart';

class _Content implements DocumentContentRepository {
  final changes = StreamController<void>.broadcast();
  final pending = <Completer<DocumentContent>>[];
  int cancelled = 0;
  @override
  Stream<void> get accessChanges => changes.stream;
  @override
  DocumentRead open(String documentId) {
    final result = Completer<DocumentContent>();
    pending.add(result);
    return DocumentRead(result: result.future, cancel: () => cancelled++);
  }
}

// Two actual PDF pages with different contents, generated without dependencies.
Uint8List _pdf() {
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << /Font << /F1 7 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Resources << /Font << /F1 7 0 R >> >> /Contents 6 0 R >>',
    for (final text in ['Page one', 'Page two'])
      '<< /Length ${'BT /F1 24 Tf 30 300 Td ($text) Tj ET'.length} >>\nstream\nBT /F1 24 Tf 30 300 Td ($text) Tj ET\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final output = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[0];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(output.length);
    output.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = output.length;
  output.write('xref\n0 ${offsets.length}\n0000000000 65535 f \n');
  for (final offset in offsets.skip(1)) {
    output.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  output.write(
    'trailer\n<< /Size ${offsets.length} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(ascii.encode(output.toString()));
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 250 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(
    ready(),
    isTrue,
    reason: 'native PDF viewer did not reach the expected state',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory cache;
  setUpAll(() async {
    cache = await Directory.systemTemp.createTemp('baity-pdf-test-');
    Pdfrx.cacheDirectoryPath = cache.path;
    await pdfrxFlutterInitialize();
  });
  tearDownAll(() async => cache.delete(recursive: true));

  late _Content repository;
  setUp(() => repository = _Content());
  tearDown(() => repository.changes.close());

  Future<void> show(WidgetTester tester, {double scale = 1}) async {
    await pumpScreen(
      tester,
      DocumentViewerPage(
        repository: repository,
        documentId: 'private-document',
        title: 'فاتورة',
      ),
      textScale: scale,
      settle: false,
    );
    repository.pending.last.complete(DocumentContent(_pdf(), DocumentMime.pdf));
    await tester.pump();
  }

  testWidgets('renders a real PDF and navigates both pages at 200% text', (
    tester,
  ) async {
    await show(tester, scale: 2);
    await _until(
      tester,
      () => find.text(DocumentText.pdfPage(1, 2)).evaluate().isNotEmpty,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('pdf-previous')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('pdf-next')));
    await _until(
      tester,
      () => find.text(DocumentText.pdfPage(2, 2)).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<IconButton>(find.byKey(const Key('pdf-next'))).onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('pdf-previous')));
    await _until(
      tester,
      () => find.text(DocumentText.pdfPage(1, 2)).evaluate().isNotEmpty,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'backgrounding removes PDF and reopening requests fresh content',
    (tester) async {
      await show(tester);
      await _until(
        tester,
        () => find.byKey(const Key('pdf-page-count')).evaluate().isNotEmpty,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(PdfDocumentPreview), findsNothing);
      expect(find.text(DocumentText.previewHidden), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.text(DocumentText.reloadPreview));
      await tester.pump();
      expect(repository.pending, hasLength(2));
      repository.pending.last.completeError(
        const AppFailure(FailureCode.denied),
      );
      await tester.pumpAndSettle();
      expect(find.text(DocumentText.previewDenied), findsOneWidget);
      expect(find.byType(PdfDocumentPreview), findsNothing);
    },
  );

  testWidgets('session change cancels a read and ignores its late PDF', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentViewerPage(
          repository: repository,
          documentId: 'private-document',
          title: 'فاتورة',
        ),
      ),
    );
    repository.changes.add(null);
    await tester.pump();
    expect(repository.cancelled, 1);
    repository.pending.single.complete(
      DocumentContent(_pdf(), DocumentMime.pdf),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PdfDocumentPreview), findsNothing);
    expect(find.text(DocumentText.previewHidden), findsOneWidget);
  });

  testWidgets('corrupt PDF shows a safe Arabic error and offers a fresh read', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentViewerPage(
          repository: repository,
          documentId: 'private-document',
          title: 'فاتورة',
        ),
      ),
    );
    repository.pending.single.complete(
      DocumentContent(
        Uint8List.fromList(ascii.encode('%PDF-damaged')),
        DocumentMime.pdf,
      ),
    );
    await _until(
      tester,
      () => find.text(DocumentText.pdfOpenFailed).evaluate().isNotEmpty,
    );
    await tester.tap(find.text(DocumentText.reloadPreview));
    await tester.pump();
    expect(repository.pending, hasLength(2));
    repository.pending.last.completeError(
      const AppFailure(FailureCode.unavailable),
    );
    await tester.pumpAndSettle();
    expect(find.text(DocumentText.previewFailed), findsOneWidget);
  });
}
