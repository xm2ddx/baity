import 'package:bayti/features/alerts/domain/attention.dart';

class FakeAttentionRepository implements AttentionRepository {
  List<HomeAttention> items = [];
  Object? failure;
  int calls = 0;
  @override
  Future<List<HomeAttention>> list(String homeId) async {
    calls++;
    if (failure != null) throw failure!;
    return items;
  }
}
