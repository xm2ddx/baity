import 'dart:io';

import 'package:flutter/services.dart';

import '../../../core/failure.dart';
import '../domain/inspection_export.dart';

class AndroidInspectionExportSaver implements InspectionExportSaver {
  static const channel = MethodChannel('com.bayti/export');
  @override
  bool get supported => Platform.isAndroid;
  @override
  Future<bool> save(
    Future<Uint8List> Function() download, {
    required InspectionExportFormat format,
  }) async {
    final target = await channel.invokeMethod<String>('choose', {
      'format': format.name,
    });
    if (target == null) return false;
    var saved = false;
    try {
      final bytes = await download();
      if (bytes.isEmpty ||
          bytes.length > format.maxBytes ||
          !_startsWith(bytes, format.signature)) {
        throw const AppFailure(FailureCode.unavailable);
      }
      saved =
          await channel.invokeMethod<bool>('write', {
            'target': target,
            'bytes': bytes,
          }) ==
          true;
      if (!saved) throw const AppFailure(FailureCode.unavailable);
      return true;
    } finally {
      if (!saved) {
        // Best effort: some document providers cannot delete a failed file.
        try {
          await channel.invokeMethod<void>('discard', {'target': target});
        } catch (_) {}
      }
    }
  }

  static bool _startsWith(Uint8List bytes, List<int> signature) {
    if (bytes.length < signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return false;
    }
    return true;
  }
}
