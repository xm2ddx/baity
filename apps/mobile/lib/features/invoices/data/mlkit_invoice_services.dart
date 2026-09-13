import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/invoice_ports.dart';

/// ML Kit text recognition (google_mlkit_text_recognition 0.17.1). On Android
/// the Latin model is bundled into the app, so reading needs no download and
/// the photo never leaves the phone.
class MlKitInvoiceTextReader implements InvoiceTextReader {
  @override
  Future<List<String>> readLines(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      return [
        for (final block in result.blocks)
          for (final line in block.lines) line.text,
      ];
    } finally {
      await recognizer.close();
    }
  }
}

/// ML Kit on-device translation (google_mlkit_translation 0.15.1). The text is
/// translated on the phone; only the language files (about 30 MB each, per
/// Google's guide) are downloaded, and only on Wi-Fi.
class MlKitInvoiceTranslator implements InvoiceTranslator {
  final _models = OnDeviceTranslatorModelManager();
  OnDeviceTranslator? _translator;

  static final _languages = [
    TranslateLanguage.english.bcpCode,
    TranslateLanguage.arabic.bcpCode,
  ];

  @override
  Future<bool> isReady() async {
    for (final language in _languages) {
      if (!await _models.isModelDownloaded(language)) return false;
    }
    return true;
  }

  @override
  Future<bool> prepare({required bool wifiOnly}) async {
    for (final language in _languages) {
      if (await _models.isModelDownloaded(language)) continue;
      if (!await _models.downloadModel(language, isWifiRequired: wifiOnly)) {
        return false;
      }
    }
    return isReady();
  }

  @override
  Future<String> toArabic(String text) => (_translator ??= OnDeviceTranslator(
    sourceLanguage: TranslateLanguage.english,
    targetLanguage: TranslateLanguage.arabic,
  )).translateText(text);
}

/// Camera or gallery through image_picker 1.2.3, without photo metadata.
class ImagePickerInvoiceSource implements InvoicePhotoSource {
  final _picker = ImagePicker();

  @override
  Future<String?> pickPhoto({required bool camera}) async {
    final file = await _picker.pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      requestFullMetadata: false,
    );
    return file?.path;
  }

  @override
  Future<void> discard(String path) async {
    try {
      await File(path).delete();
    } catch (_) {
      // image_picker keeps its copies in the app cache, which the system also
      // clears; a failed delete is not worth failing the reading for.
    }
  }
}
