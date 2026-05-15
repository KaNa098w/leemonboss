import 'package:equatable/equatable.dart';

class RecentChange extends Equatable {
  const RecentChange({
    required this.entityType,
    required this.operation,
    required this.changedAt,
  });

  final String entityType;
  final String operation;
  final DateTime changedAt;

  @override
  List<Object?> get props => [entityType, operation, changedAt];
}
