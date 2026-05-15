import 'package:equatable/equatable.dart';

class DashboardSummary extends Equatable {
  const DashboardSummary({
    required this.revenue,
    required this.profit,
    required this.checksCount,
    required this.averageCheck,
  });

  final double revenue;
  final double profit;
  final int checksCount;
  final double averageCheck;

  @override
  List<Object?> get props => [revenue, profit, checksCount, averageCheck];
}
