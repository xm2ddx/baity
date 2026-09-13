import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../domain/invoice_ports.dart';
import '../domain/invoice_reading.dart';

/// Reads an English invoice photo on the phone, suggests an amount and a date,
/// and translates the text to Arabic once the language files are present.
class InvoiceReadingController extends ChangeNotifier {
  InvoiceReadingController(this.services, {DateTime Function()? today})
    : _today = today ?? DateTime.now;

  /// Bounds on what is kept and translated from one photo.
  static const maxLines = 80;
  static const maxLineLength = 300;

  final InvoiceReadingServices services;
  final DateTime Function() _today;

  List<ReadLine> lines = const [];
  InvoiceSuggestions? suggestions;
  bool busy = false;
  bool read = false;
  bool translationReady = false;
  bool translationUnavailable = false;
  String? error;
  bool _disposed = false;

  Future<void> checkTranslation() async {
    try {
      translationReady = await services.translator.isReady();
    } catch (_) {
      translationReady = false;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> readPhoto({required bool camera}) => _run(() async {
    final path = await services.photos.pickPhoto(camera: camera);
    if (path == null) return;
    List<String> raw;
    try {
      raw = await services.reader.readLines(path);
    } finally {
      await services.photos.discard(path);
    }
    final kept = raw
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .take(maxLines)
        .map(
          (line) => line.length > maxLineLength
              ? line.substring(0, maxLineLength)
              : line,
        )
        .toList(growable: false);
    read = true;
    lines = [for (final line in kept) ReadLine(line)];
    suggestions = kept.isEmpty
        ? null
        : InvoiceParser.parse(kept, today: _today());
    if (translationReady && kept.isNotEmpty) await _translate();
  });

  /// The user agreed to download the language files, on Wi-Fi only.
  Future<void> enableTranslation() => _run(() async {
    translationUnavailable = false;
    if (!await services.translator.prepare(wifiOnly: true)) {
      translationUnavailable = true;
      return;
    }
    translationReady = true;
    if (lines.isNotEmpty) await _translate();
  });

  Future<void> _translate() async {
    final translated = <ReadLine>[];
    for (final line in lines) {
      translated.add(
        ReadLine(
          line.original,
          await services.translator.toArabic(line.original),
        ),
      );
    }
    lines = translated;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      error = failureMessage(
        e is AppFailure ? e : const AppFailure(FailureCode.unavailable),
      );
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
