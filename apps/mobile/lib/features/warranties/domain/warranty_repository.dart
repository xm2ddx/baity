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
}
