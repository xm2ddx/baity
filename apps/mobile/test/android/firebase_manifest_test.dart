import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Firebase creates no token and collects no analytics before opt-in', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    for (final name in [
      'firebase_messaging_auto_init_enabled',
      'firebase_analytics_collection_enabled',
    ]) {
      expect(
        manifest,
        contains('<meta-data android:name="$name" android:value="false" />'),
        reason: '$name must be off in the manifest',
      );
    }
  });
}
