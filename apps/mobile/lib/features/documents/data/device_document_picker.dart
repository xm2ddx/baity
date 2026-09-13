import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/document_file.dart';
import '../domain/document_picker.dart';

/// image_picker 1.2.3 and file_selector 1.1.0, both published by flutter.dev
/// (docs/SOURCES.md). Nothing here decides what is acceptable: the bytes are
/// checked by [prepareDocument], not by the file name or the picker's filter.
class DeviceDocumentPicker implements DocumentPicker {
  final ImagePicker _images = ImagePicker();

  static const _documents = XTypeGroup(
    label: 'documents',
    extensions: ['pdf', 'jpg', 'jpeg', 'png'],
    mimeTypes: ['application/pdf', 'image/jpeg', 'image/png'],
    uniformTypeIdentifiers: ['com.adobe.pdf', 'public.jpeg', 'public.png'],
  );

  @override
  Future<ChosenFile?> pick(PickSource source) async {
    final XFile? file = switch (source) {
      // requestFullMetadata: false keeps iOS from asking for, and attaching,
      // the photo's location in the first place.
      PickSource.camera => await _images.pickImage(
        source: ImageSource.camera,
        requestFullMetadata: false,
      ),
      PickSource.gallery => await _images.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      ),
      PickSource.files => await openFile(
        acceptedTypeGroups: const [_documents],
      ),
    };
    if (file == null) return null;
    if (await file.length() > maxPdfBytes) {
      throw const DocumentTooLargeException();
    }
    return ChosenFile(name: file.name, bytes: await file.readAsBytes());
  }
}
