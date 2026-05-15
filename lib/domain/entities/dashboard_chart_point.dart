import 'package:equatable/equatable.dart';

class DashboardChartPoint extends Equatable {
  const DashboardChartPoint({
    required this.label,
    required this.revenue,
    required this.profit,
  });

  final String label;
  final double revenue;
  final double profit;

  @override
  List<Object?> get props => [label, revenue, profit];
}
