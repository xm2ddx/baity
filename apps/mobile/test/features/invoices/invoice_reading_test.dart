import 'package:bayti/features/invoices/domain/invoice_reading.dart';
import 'package:bayti/features/invoices/presentation/invoice_reading_controller.dart';
import 'package:bayti/features/invoices/presentation/invoice_reading_page.dart';
import 'package:bayti/l10n/invoice_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/invoice_fake.dart';
import '../../support/pump.dart';

void main() {
  final today = DateTime(2026, 9, 13);

  group('controller', () {
    test(
      'the photo is deleted after reading, even when reading fails',
      () async {
        final fake = fakeInvoiceServices();
        final controller = InvoiceReadingController(
          fake.services,
          today: () => today,
        );

        await controller.readPhoto(camera: true);
        expect(fake.photos.discarded, ['/cache/invoice.jpg']);
        expect(controller.suggestions!.amount!.amount, '1380.00');

        fake.reader.failure = Exception('recognizer crashed');
        await controller.readPhoto(camera: false);
        expect(fake.photos.discarded, hasLength(2));
        expect(controller.error, isNotNull);
      },
    );

    test('a cancelled pick reads nothing', () async {
      final fake = fakeInvoiceServices()..photos.path = null;
      final controller = InvoiceReadingController(fake.services);
      await controller.readPhoto(camera: true);
      expect(controller.read, isFalse);
      expect(fake.photos.discarded, isEmpty);
    });

    test(
      'blank lines are dropped, and lines and their length are capped',
      () async {
        final fake = fakeInvoiceServices();
        fake.reader.lines = [
          '   ',
          'x' * 500,
          for (var i = 0; i < 200; i++) 'line $i',
        ];
        final controller = InvoiceReadingController(
          fake.services,
          today: () => today,
        );
        await controller.readPhoto(camera: true);

        expect(controller.lines, hasLength(InvoiceReadingController.maxLines));
        expect(
          controller.lines.first.original.length,
          InvoiceReadingController.maxLineLength,
        );
      },
    );

    test(
      'nothing is translated until the user agrees; the download is Wi-Fi only',
      () async {
        final fake = fakeInvoiceServices();
        final controller = InvoiceReadingController(
          fake.services,
          today: () => today,
        );
        await controller.checkTranslation();
        await controller.readPhoto(camera: true);
        expect(fake.translator.translated, isEmpty);
        expect(controller.lines.first.arabic, isNull);

        fake.translator.prepareSucceeds = false;
        await controller.enableTranslation();
        expect(fake.translator.prepareCalls, [true]);
        expect(controller.translationUnavailable, isTrue);
        expect(fake.translator.translated, isEmpty);

        fake.translator.prepareSucceeds = true;
        await controller.enableTranslation();
        expect(controller.translationReady, isTrue);
        expect(controller.lines.first.arabic, 'عربي: ACME SUPPLIES');
      },
    );

    test(
      'once the language files are present, reading translates straight away',
      () async {
        final fake = fakeInvoiceServices()..translator.ready = true;
        final controller = InvoiceReadingController(
          fake.services,
          today: () => today,
        );
        await controller.checkTranslation();
        await controller.readPhoto(camera: true);
        expect(
          controller.lines.map((l) => l.arabic),
          everyElement(startsWith('عربي: ')),
        );
      },
    );
  });

  group('screen', () {
    /// Opens the page from a host button so the returned value can be read.
    Future<ValueNotifier<InvoiceSuggestions?>> open(
      WidgetTester tester,
      FakeInvoiceReader reader, {
      double scale = 1,
      bool translationReady = false,
    }) async {
      final fake = fakeInvoiceServices();
      fake.reader.lines = reader.lines;
      fake.translator.ready = translationReady;
      final result = ValueNotifier<InvoiceSuggestions?>(null);
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('host-open'),
                onPressed: () async {
                  result.value = await Navigator.of(context)
                      .push<InvoiceSuggestions>(
                        MaterialPageRoute(
                          builder: (_) =>
                              InvoiceReadingPage(services: fake.services),
                        ),
                      );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
        textScale: scale,
      );
      await tester.tap(find.byKey(const Key('host-open')));
      await tester.pumpAndSettle();
      // At 200% text the intro pushes the buttons below the fold.
      final gallery = find.byKey(const Key('invoice-gallery'));
      await tester.scrollUntilVisible(
        gallery,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(gallery);
      await tester.pumpAndSettle();
      await tester.tap(gallery);
      await tester.pumpAndSettle();
      return result;
    }

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'suggestions show their source line and are returned only on request',
      (tester) async {
        final result = await open(
          tester,
          FakeInvoiceReader()
            ..lines = ['Invoice Date: 2026-09-01', 'Grand Total SAR 1,380.00'],
        );
        expect(find.text('1380.00 SAR'), findsOneWidget);
        expect(
          find.text(InvoiceText.readFrom('Grand Total SAR 1,380.00')),
          findsOneWidget,
        );
        expect(result.value, isNull);

        await tapVisible(tester, find.byKey(const Key('invoice-use')));
        expect(result.value!.amount!.amount, '1380.00');
        expect(result.value!.date!.date, DateTime(2026, 9, 1));
      },
    );

    testWidgets('a dollar amount is shown with a warning and never returned', (
      tester,
    ) async {
      final result = await open(
        tester,
        FakeInvoiceReader()
          ..lines = ['Date 2026-09-02', r'Amount Due $ 249.90'],
      );
      expect(find.text(InvoiceText.otherCurrency('USD')), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('invoice-use')));
      expect(result.value!.amount, isNull);
      expect(result.value!.date, isNotNull);
    });

    testWidgets(
      'an ambiguous date is explained, and with nothing usable the button stays off',
      (tester) async {
        await open(
          tester,
          FakeInvoiceReader()..lines = ['Date 03/04/2026', 'Thanks'],
        );
        expect(find.text(InvoiceText.ambiguousDate), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('invoice-use')))
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets(
      'after agreeing to the download, each line shows its Arabic beside the original, at 200% text',
      (tester) async {
        await open(
          tester,
          FakeInvoiceReader()
            ..lines = ['ACME SUPPLIES', 'Grand Total SAR 10.00'],
          scale: 2,
        );
        await tapVisible(
          tester,
          find.byKey(const Key('invoice-download-translation')),
        );
        await tester.scrollUntilVisible(
          find.text('عربي: ACME SUPPLIES'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('ACME SUPPLIES'), findsOneWidget);
        expect(find.text('عربي: ACME SUPPLIES'), findsOneWidget);
        expect(
          find.byKey(const Key('invoice-translation-offer')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
