import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every storage location Android's backup rules can name.
const _domains = [
  'root',
  'file',
  'database',
  'sharedpref',
  'external',
  'device_root',
  'device_file',
  'device_database',
  'device_sharedpref',
];

const _main = 'android/app/src/main';

void main() {
  String read(String path) => File('$_main/$path').readAsStringSync();

  void expectEverythingExcluded(String rules, String where) {
    expect(rules, isNot(contains('<include')), reason: where);
    for (final domain in _domains) {
      expect(
        rules,
        contains('<exclude domain="$domain" path="." />'),
        reason: '$where must exclude $domain',
      );
    }
  }

  test('the app opts out of Android backup in the manifest', () {
    final manifest = read('AndroidManifest.xml');
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  test(
    'Android 12+ excludes everything from cloud backup and device transfer',
    () {
      final rules = read('res/xml/data_extraction_rules.xml');
      for (final section in ['cloud-backup', 'device-transfer']) {
        // A missing section means that transfer type copies everything.
        final body = RegExp('<$section>([\\s\\S]*?)</$section>')
            .firstMatch(rules)
            ?.group(1);
        expect(body, isNotNull, reason: '$section section is required');
        expectEverythingExcluded(body!, section);
      }
    },
  );

  test('Android 11 and lower excludes everything from backup', () {
    expectEverythingExcluded(
      read('res/xml/backup_rules.xml'),
      'full-backup-content',
    );
  });
}
