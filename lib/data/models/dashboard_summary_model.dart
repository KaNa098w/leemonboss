import '../../domain/entities/dashboard_summary.dart';

class DashboardSummaryModel extends DashboardSummary {
  const DashboardSummaryModel({
    required super.revenue,
    required super.profit,
    required super.checksCount,
    required super.averageCheck,
  });

  factory DashboardSummaryModel.fromJson(Map<String, dynamic> json) {
    return DashboardSummaryModel(
      revenue: (json['revenue'] as num?)?.toDouble() ?? 0,
      profit: (json['profit'] as num?)?.toDouble() ?? 0,
      checksCount: (json['checks_count'] as num?)?.toInt() ?? 0,
      averageCheck: (json['average_check'] as num?)?.toDouble() ?? 0,
    );
  }
}
