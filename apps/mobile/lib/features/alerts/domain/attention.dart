enum AttentionKind { maintenance, warranty }

enum AttentionPriority { urgent, soon, later }

class HomeAttention {
  const HomeAttention({
    required this.kind,
    required this.sourceId,
    required this.assetId,
    required this.assetName,
    required this.title,
    required this.dueOn,
    required this.daysRemaining,
    required this.priority,
  });

  final AttentionKind kind;
  final String sourceId, assetId, assetName, title;
  final DateTime dueOn;
  // Calculated on the server in the home's timezone, never from the phone clock.
  final int daysRemaining;
  final AttentionPriority priority;
}

abstract interface class AttentionRepository {
  Future<List<HomeAttention>> list(String homeId);
}
