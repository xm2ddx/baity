import '../../documents/domain/document.dart';

/// A documentary record of a home's condition at one moment: move-in,
/// move-out or periodic. It records what was observed; it is not a legal
/// finding and never a judgement of why something differs or who caused it.
enum InspectionKind {
  moveIn('move_in'),
  moveOut('move_out'),
  periodic('periodic'),
  unknown(null);

  const InspectionKind(this.code);

  final String? code;

  static InspectionKind fromCode(Object? code) => values.firstWhere(
    (kind) => kind.code != null && kind.code == code,
    orElse: () => InspectionKind.unknown,
  );
}

enum InspectionState {
  draft('draft'),
  uploading('uploading'),
  finalized('finalized'),
  unknown(null);

  const InspectionState(this.code);

  final String? code;

  static InspectionState fromCode(Object? code) => values.firstWhere(
    (state) => state.code != null && state.code == code,
    orElse: () => InspectionState.unknown,
  );
}

enum ItemCondition {
  good('good'),
  minorDamage('minor_damage'),
  majorDamage('major_damage'),

  /// Explicitly not looked at. Never shown or counted as good.
  notInspected('not_inspected'),
  unknown(null);

  const ItemCondition(this.code);

  final String? code;

  bool get isDamage => this == minorDamage || this == majorDamage;

  static ItemCondition fromCode(Object? code) => values.firstWhere(
    (condition) => condition.code != null && condition.code == code,
    orElse: () => ItemCondition.unknown,
  );
}

class InspectionSummary {
  const InspectionSummary({
    required this.id,
    required this.kind,
    required this.state,
    required this.createdAt,
    required this.createdByMe,
    required this.items,
    required this.notInspected,
    required this.damaged,
    this.finalizedAt,
    this.correctsReportId,
  });

  final String id;
  final InspectionKind kind;
  final InspectionState state;
  final DateTime createdAt;
  final DateTime? finalizedAt;
  final String? correctsReportId;
  final bool createdByMe;
  final int items;
  final int notInspected;
  final int damaged;
}

/// A photo attached to an item. It is an ordinary private document, and it is
/// evidence only once its scan is clean.
class InspectionMedia {
  const InspectionMedia({
    required this.id,
    required this.documentId,
    required this.state,
    required this.readable,
    required this.receivedAt,
    this.title,
  });

  final String id;
  final String documentId;

  /// Null when this user may not read the document.
  final String? title;

  /// The document's scan state, as the server reports it.
  final DocumentState state;

  /// False when someone else attached a document this user may not open.
  final bool readable;

  /// When the server first received the photo — not when it was taken.
  final DateTime receivedAt;

  bool get pending =>
      state == DocumentState.reserved ||
      state == DocumentState.quarantined ||
      state == DocumentState.scanning;

  /// Rejected, being deleted, or in a state this build does not know: none of
  /// these can be counted as evidence.
  bool get unusable =>
      state == DocumentState.rejected ||
      state == DocumentState.deleting ||
      state == DocumentState.unknown;
}

class InspectionItem {
  const InspectionItem({
    required this.id,
    required this.roomName,
    required this.condition,
    required this.revision,
    this.roomId,
    this.assetId,
    this.assetName,
    this.notes,
    this.media = const [],
  });

  final String id;

  /// Null once the room itself was deleted; [roomName] is what the report kept.
  final String? roomId;
  final String roomName;
  final String? assetId;
  final String? assetName;
  final ItemCondition condition;
  final String? notes;
  final int revision;
  final List<InspectionMedia> media;
}

class InspectionReport {
  const InspectionReport({
    required this.id,
    required this.kind,
    required this.state,
    required this.createdAt,
    required this.createdByMe,
    required this.revision,
    required this.canEdit,
    required this.canCorrect,
    required this.items,
    this.finalizedAt,
    this.correctsReportId,
    this.comparedReportId,
    this.electricityKwh,
    this.waterM3,
    this.keysCount,
    this.remotesCount,
    this.notes,
    this.expectedMediaCount = 0,
  });

  final String id;
  final InspectionKind kind;
  final InspectionState state;
  final DateTime createdAt;

  /// The server's clock when the report was closed. It proves when the report
  /// was closed, not when anything in it happened.
  final DateTime? finalizedAt;
  final bool createdByMe;
  final String? correctsReportId;
  final String? comparedReportId;

  /// Exact decimal text as stored; never parsed into a double.
  final String? electricityKwh;
  final String? waterM3;
  final int? keysCount;
  final int? remotesCount;
  final String? notes;
  final int revision;

  /// How many photos the server expects to be confirmed before closing.
  final int expectedMediaCount;

  /// Decided by the server for this user; the app does not second-guess it.
  final bool canEdit;
  final bool canCorrect;
  final List<InspectionItem> items;

  int get notInspectedCount => items
      .where((item) => item.condition == ItemCondition.notInspected)
      .length;

  Iterable<InspectionMedia> get _media => items.expand((item) => item.media);

  int get mediaCount => _media.length;
  int get pendingMediaCount => _media.where((media) => media.pending).length;
  int get unusableMediaCount => _media.where((media) => media.unusable).length;
}

class ReportDetailsDraft {
  const ReportDetailsDraft({
    this.electricityKwh,
    this.waterM3,
    this.keysCount,
    this.remotesCount,
    this.notes,
  });

  final String? electricityKwh;
  final String? waterM3;
  final int? keysCount;
  final int? remotesCount;
  final String? notes;
}

abstract interface class InspectionRepository {
  /// Null when this user may not see the home's inspections.
  Future<List<InspectionSummary>?> list(String homeId);

  /// Null when this user may not read the report.
  Future<InspectionReport?> read(String homeId, String reportId);

  Future<String> start(
    String homeId, {
    required InspectionKind kind,
    required String key,
    String? comparedReportId,
  });

  /// Sends the report's revision; returns the stored one.
  Future<int> updateDetails(
    String homeId,
    InspectionReport report,
    ReportDetailsDraft draft,
  );

  Future<String> addItem(
    String homeId,
    String reportId, {
    required String roomId,
    required String key,
    String? assetId,
  });

  /// Sends the item's revision; returns the stored one.
  Future<int> updateItem(
    String homeId,
    String reportId,
    InspectionItem item, {
    required ItemCondition condition,
    String? notes,
  });

  /// Attaches an uploaded document as a photo. [clientMediaId] makes a retry
  /// return the first attachment.
  Future<String> attachMedia(
    String homeId,
    String reportId, {
    required String itemId,
    required String documentId,
    required String clientMediaId,
  });

  /// Removes a photo from a draft; the document itself stays.
  Future<void> removeMedia(
    String homeId,
    String reportId,
    InspectionMedia media,
  );

  /// Returns the server time the report was closed.
  Future<DateTime> finalize(String homeId, InspectionReport report);

  Future<String> startCorrection(
    String homeId,
    String reportId, {
    required String key,
  });

  Future<void> deleteDraft(String homeId, InspectionReport report);
}

/// Arabic-Indic and Persian digits, and the Arabic decimal separator, become
/// ASCII. Returns '' for an empty field, the normalised reading when it is
/// valid, and null when it is not a reading — nothing is rounded or guessed.
String? normalizeReading(String input) {
  final buffer = StringBuffer();
  for (final rune in input.trim().runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    } else if (rune == 0x066B) {
      buffer.write('.');
    } else {
      buffer.writeCharCode(rune);
    }
  }
  final value = buffer.toString();
  if (value.isEmpty) return '';
  return RegExp(r'^[0-9]{1,9}(\.[0-9]{1,3})?$').hasMatch(value) ? value : null;
}

/// Trailing zeros the database adds (12345.500) are noise on screen. The
/// digits themselves are never changed.
String? displayReading(String? stored) {
  if (stored == null) return null;
  if (!stored.contains('.')) return stored;
  return stored
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// The title a photo document is saved under, within the documents' limit.
String inspectionPhotoTitle(String roomName, String suffix) {
  final title = '$roomName — $suffix';
  final runes = title.runes.toList();
  return runes.length <= 120 ? title : String.fromCharCodes(runes.take(120));
}

class ComparisonRow {
  const ComparisonRow({
    required this.roomName,
    this.assetName,
    this.before,
    this.after,
  });

  final String roomName;
  final String? assetName;

  /// Null when the item is not part of that report.
  final ItemCondition? before;
  final ItemCondition? after;

  bool get changed => before != after;
}

/// Lines two reports up by room and appliance. It shows what each report
/// recorded and deliberately says nothing about why a condition differs.
List<ComparisonRow> compareInspections(
  InspectionReport before,
  InspectionReport after,
) {
  // A deleted room loses its id in every report at once, so the kept name is
  // the fallback that still lines the two up.
  String keyOf(InspectionItem item) => item.roomId != null
      ? 'id:${item.roomId}|${item.assetId ?? ''}'
      : 'name:${item.roomName}|${item.assetName ?? ''}';

  final beforeByKey = {for (final item in before.items) keyOf(item): item};
  final seen = <String>{};
  final rows = <ComparisonRow>[];
  for (final item in after.items) {
    final key = keyOf(item);
    seen.add(key);
    rows.add(
      ComparisonRow(
        roomName: item.roomName,
        assetName: item.assetName,
        before: beforeByKey[key]?.condition,
        after: item.condition,
      ),
    );
  }
  for (final item in before.items) {
    if (!seen.contains(keyOf(item))) {
      rows.add(
        ComparisonRow(
          roomName: item.roomName,
          assetName: item.assetName,
          before: item.condition,
        ),
      );
    }
  }
  return rows;
}
