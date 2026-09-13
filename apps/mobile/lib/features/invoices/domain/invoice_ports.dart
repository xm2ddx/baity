/// A photo of an invoice, as a file path on the phone.
abstract interface class InvoicePhotoSource {
  /// Null when the user cancelled.
  Future<String?> pickPhoto({required bool camera});

  /// Removes the temporary copy once its text has been read.
  Future<void> discard(String path);
}

/// On-device text recognition for Latin script.
abstract interface class InvoiceTextReader {
  Future<List<String>> readLines(String path);
}

/// On-device English to Arabic translation.
abstract interface class InvoiceTranslator {
  /// Whether the language files are already on the phone.
  Future<bool> isReady();

  /// Downloads missing language files. With [wifiOnly] a phone on mobile data
  /// downloads nothing and this returns false.
  Future<bool> prepare({required bool wifiOnly});

  Future<String> toArabic(String text);
}

class InvoiceReadingServices {
  const InvoiceReadingServices({
    required this.photos,
    required this.reader,
    required this.translator,
  });

  final InvoicePhotoSource photos;
  final InvoiceTextReader reader;
  final InvoiceTranslator translator;
}
