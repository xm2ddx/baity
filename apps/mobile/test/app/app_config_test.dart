import 'package:bayti/app/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const supabase = AppConfig(
    supabaseUrl: 'https://example.supabase.co',
    supabasePublishableKey: 'sb_publishable_example',
  );

  test(
    'a build without Firebase settings is still complete, without alerts',
    () {
      expect(supabase.isComplete, isTrue);
      expect(supabase.hasFirebase, isFalse);
    },
  );

  test('Firebase is on only when all four values are present', () {
    const all = AppConfig(
      supabaseUrl: 'https://example.supabase.co',
      supabasePublishableKey: 'sb_publishable_example',
      firebaseApiKey: 'api-key',
      firebaseAppId: '1:123:android:abc',
      firebaseSenderId: '123',
      firebaseProjectId: 'bayti-example',
    );
    expect(all.hasFirebase, isTrue);

    const partial = AppConfig(
      supabaseUrl: 'https://example.supabase.co',
      supabasePublishableKey: 'sb_publishable_example',
      firebaseApiKey: 'api-key',
      firebaseAppId: '1:123:android:abc',
      firebaseSenderId: ' ',
      firebaseProjectId: 'bayti-example',
    );
    expect(partial.hasFirebase, isFalse);
  });
}
