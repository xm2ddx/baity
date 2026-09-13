import 'package:bayti/features/invoices/domain/invoice_ports.dart';

class FakeInvoicePhotos implements InvoicePhotoSource {
  String? path = '/cache/invoice.jpg';
  final picks = <bool>[];
  final discarded = <String>[];

  @override
  Future<String?> pickPhoto({required bool camera}) async {
    picks.add(camera);
    return path;
  }

  @override
  Future<void> discard(String path) async => discarded.add(path);
}

class FakeInvoiceReader implements InvoiceTextReader {
  List<String> lines = [
    'ACME SUPPLIES',
    'Date: 2026-09-01',
    'Grand Total SAR 1,380.00',
  ];
  Object? failure;

  @override
  Future<List<String>> readLines(String path) async {
    final pending = failure;
    if (pending != null) throw pending;
    return lines;
  }
}

class FakeInvoiceTranslator implements InvoiceTranslator {
  bool ready = false;
  bool prepareSucceeds = true;
  final prepareCalls = <bool>[];
  final translated = <String>[];

  @override
  Future<bool> isReady() async => ready;

  @override
  Future<bool> prepare({required bool wifiOnly}) async {
    prepareCalls.add(wifiOnly);
    if (prepareSucceeds) ready = true;
    return prepareSucceeds;
  }

  @override
  Future<String> toArabic(String text) async {
    translated.add(text);
    return 'عربي: $text';
  }
}

({
  InvoiceReadingServices services,
  FakeInvoicePhotos photos,
  FakeInvoiceReader reader,
  FakeInvoiceTranslator translator,
})
fakeInvoiceServices() {
  final photos = FakeInvoicePhotos();
  final reader = FakeInvoiceReader();
  final translator = FakeInvoiceTranslator();
  return (
    services: InvoiceReadingServices(
      photos: photos,
      reader: reader,
      translator: translator,
    ),
    photos: photos,
    reader: reader,
    translator: translator,
  );
}
