# R8 rules for release builds (code shrinking is always on in Flutter release
# builds: docs.flutter.dev/deployment/android).
#
# google_mlkit_text_recognition references the optional Chinese, Devanagari,
# Japanese and Korean recognizers. The app bundles only the Latin model
# (docs/PHASE_8A_REVIEW.md), so those classes are absent on purpose. These lines
# are the ones the Android Gradle plugin generated in missing_rules.txt for the
# first release build, 2026-09-14.
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
