import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../../l10n/document_text.dart';
import '../../homes/domain/home.dart';
import '../domain/document.dart';
import '../domain/document_file.dart';
import '../domain/document_picker.dart';
import '../domain/document_repository.dart';

/// Choosing a file, preparing it on the phone, and uploading it.
///
/// Three outcomes are kept apart: uploaded (now being scanned), refused by the
/// server (certain, safe to try again), and unknown (the connection dropped
/// before an answer — the user is told to check the list rather than upload a
/// second copy).
class DocumentUploadController extends ChangeNotifier {
  DocumentUploadController({
    required this.repository,
    required this.picker,
    required this.home,
  });

  final DocumentRepository repository;
  final DocumentPicker picker;
  final Home home;

  PreparedDocument? file;
  String? fileName;
  DocumentProblem? problem;
  String? error;
  bool busy = false;
  bool uploaded = false;

  /// The uploaded document, so a caller can attach it to something.
  String? uploadedDocumentId;
  bool outcomeUnknown = false;
  bool _disposed = false;
  final _key = IdempotencyKey();

  bool get canUpload => home.role != HomeRole.viewer;

  Future<void> choose(PickSource source) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    problem = null;
    outcomeUnknown = false;
    notifyListeners();
    try {
      final chosen = await picker.pick(source);
      if (chosen == null) return; // cancelled: the current file stays
      final prepared = prepareDocument(chosen.bytes);
      if (prepared.problem != null) {
        _clearFile(prepared.problem);
      } else {
        file = prepared.document;
        fileName = chosen.name;
        // A different file is a different request, even at the same size.
        _key.reset();
      }
    } on DocumentTooLargeException {
      _clearFile(DocumentProblem.tooLarge);
    } catch (_) {
      error = DocumentText.pickFailed;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _clearFile(DocumentProblem? reason) {
    problem = reason;
    file = null;
    fileName = null;
  }

  Future<bool> upload({
    required String title,
    required DocumentKind kind,
    required bool consent,
  }) async {
    if (busy || _disposed) return false;
    final prepared = file;
    final cleanTitle = title.trim();
    busy = true;
    error = null;
    outcomeUnknown = false;
    notifyListeners();
    try {
      if (!canUpload) throw const AppFailure(FailureCode.denied);
      if (prepared == null ||
          cleanTitle.isEmpty ||
          cleanTitle.runes.length > 120 ||
          kind == DocumentKind.unknown) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      if (!consent) {
        error = DocumentText.consentRequired;
        return false;
      }
      final intent = await repository.requestUpload(
        home.id,
        title: cleanTitle,
        kind: kind,
        file: prepared,
        key: _key.forPayload(
          jsonEncode([
            home.id,
            cleanTitle,
            kind.code,
            prepared.bytes.length,
            prepared.mime.code,
          ]),
        ),
      );
      // The reservation exists. If sending the bytes fails, that intent is
      // spent on the server, so the next attempt must reserve afresh.
      _key.completed();
      uploadedDocumentId = await repository.uploadContent(
        intent,
        prepared.bytes,
      );
      uploaded = true;
      return true;
    } on UploadOutcomeUnknown {
      outcomeUnknown = true;
      error = DocumentText.uploadOutcomeUnknown;
      return false;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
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
