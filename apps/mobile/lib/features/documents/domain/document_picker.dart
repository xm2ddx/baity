import 'document_file.dart';

enum PickSource { camera, gallery, files }

/// Port for getting a file from the device. Kept apart from the plugins so the
/// whole upload flow can be tested without a phone.
abstract interface class DocumentPicker {
  /// Null when the user cancelled. Throws [DocumentTooLargeException] when the
  /// file is too large to read.
  Future<ChosenFile?> pick(PickSource source);
}
