import 'package:equatable/equatable.dart';

class DirectorPos extends Equatable {
  const DirectorPos({
    required this.id,
    required this.name,
    required this.accountId,
    required this.storeId,
    required this.organizationId,
  });

  final String id;
  final String name;
  final String accountId;
  final String storeId;
  final String organizationId;

  @override
  List<Object?> get props => [id, name, accountId, storeId, organizationId];
}
