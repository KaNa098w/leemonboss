import 'package:equatable/equatable.dart';

class TopCategory extends Equatable {
  const TopCategory({
    required this.name,
    required this.revenue,
    required this.percentage,
  });

  final String name;
  final double revenue;
  final double percentage;

  @override
  List<Object?> get props => [name, revenue, percentage];
}
