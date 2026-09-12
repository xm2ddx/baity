import '../../../core/failure.dart';

enum WarrantyTerm {
  fixed,
  lifetime,
  unknown,
  unsupported;

  static WarrantyTerm fromCode(Object? value) => switch (value) {
    'fixed' => fixed,
    'lifetime' => lifetime,
    'unknown' => unknown,
    _ => unsupported,
  };
}

/// Date-only values stay date-only: no timezone conversion changes a policy's
/// printed expiry. Strict parsing rejects Dart's overflowing date normalization.
DateTime? warrantyDate(String value) {
  if (value.trim().isEmpty) return null;
  final text = value.trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) {
    throw const AppFailure(FailureCode.invalidInput);
  }
  final parsed = DateTime.tryParse(text);
  if (parsed == null ||
      parsed.year < 1900 ||
      warrantyDateText(parsed) != text) {
    throw const AppFailure(FailureCode.invalidInput);
  }
  return parsed;
}

String warrantyDateText(DateTime? value) => value == null
    ? ''
    : '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

class WarrantyDraft {
  const WarrantyDraft({
    required this.coverageScope,
    required this.term,
    this.provider = '',
    this.startDate = '',
    this.endDate = '',
    this.notes = '',
    this.contact = '',
    this.userConfirmed = false,
  });

  final String coverageScope, provider, startDate, endDate, notes, contact;
  final WarrantyTerm term;
  final bool userConfirmed;

  Map<String, Object?> fields() {
    final scope = coverageScope.trim();
    if (scope.isEmpty ||
        scope.runes.length > 200 ||
        provider.trim().runes.length > 120 ||
        notes.trim().runes.length > 2000 ||
        contact.trim().runes.length > 240 ||
        term == WarrantyTerm.unsupported) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final start = warrantyDate(startDate), end = warrantyDate(endDate);
    if ((term == WarrantyTerm.fixed && end == null) ||
        (term != WarrantyTerm.fixed && end != null) ||
        (start != null && end != null && end.isBefore(start))) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    String? optional(String value) =>
        value.trim().isEmpty ? null : value.trim();
    return {
      'provider': optional(provider),
      'coverage_scope': scope,
      'term_kind': term.name,
      'start_date': optional(warrantyDateText(start)),
      'end_date': optional(warrantyDateText(end)),
      'coverage_notes': optional(notes),
      'claim_contact': optional(contact),
      'user_confirmed': userConfirmed,
    };
  }
}

class Warranty {
  const Warranty({
    required this.id,
    required this.revision,
    required this.draft,
    this.verification = 'unverified',
  });

  final String id;
  final int revision;
  final WarrantyDraft draft;
  final String verification;
}

/// A document the user attached as the source of a warranty record.
///
/// It is provenance, never manufacturer verification: a user-uploaded invoice
/// proves what the user has, not what the manufacturer commits to (§7).
class WarrantyEvidence {
  const WarrantyEvidence({
    required this.documentId,
    required this.title,
    this.locator,
  });

  final String documentId;
  final String title;

  /// Where inside the document the claim sits (page, line). Optional and free
  /// text; nothing is parsed out of the file itself at this stage.
  final String? locator;
}
