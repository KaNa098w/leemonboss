import '../../domain/entities/recent_change.dart';

class RecentChangeModel extends RecentChange {
  const RecentChangeModel({
    required super.entityType,
    required super.operation,
    required super.changedAt,
  });

  factory RecentChangeModel.fromJson(Map<String, dynamic> json) {
    return RecentChangeModel(
      entityType: (json['entity_type'] ?? '') as String,
      operation: (json['operation'] ?? '') as String,
      changedAt: DateTime.parse(json['changed_at'] as String),
    );
  }
}
