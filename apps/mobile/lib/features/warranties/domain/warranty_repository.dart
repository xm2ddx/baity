import 'warranty.dart';

abstract interface class WarrantyRepository {
  Future<List<Warranty>> list(String homeId, String assetId);
  Future<void> save(
    String homeId,
    String assetId,
    Map<String, Object?> fields,
    String key, {
    Warranty? existing,
  });
  Future<void> delete(String homeId, Warranty warranty, String key);

  Future<List<WarrantyEvidence>> evidence(String homeId, String warrantyId);

  /// Attaches a ready document as the source of this record. [key] makes a retry
  /// after an uncertain result return the first attachment, not a second one.
  Future<void> attachEvidence(
    String homeId,
    Warranty warranty,
    String documentId,
    String? locator,
    String key,
  );
}
