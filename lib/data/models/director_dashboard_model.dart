import '../../domain/entities/dashboard_period.dart';
import '../../domain/entities/dashboard_query.dart';
import '../../domain/entities/director_dashboard.dart';
import 'dashboard_chart_point_model.dart';
import 'dashboard_summary_model.dart';
import 'recent_change_model.dart';
import 'top_category_model.dart';

class DirectorDashboardModel extends DirectorDashboard {
  const DirectorDashboardModel({
    required super.filters,
    required super.summary,
    required super.chartPoints,
    required super.topCategories,
    required super.recentChanges,
  });

  factory DirectorDashboardModel.fromJson(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>;
    final filters = data['filters'] as Map<String, dynamic>? ?? const {};
    final charts = data['charts'] as Map<String, dynamic>? ?? const {};

    final profitBars = (charts['profit_bar'] as List<dynamic>?) ?? const [];
    final revenueLine = (charts['revenue_line'] as List<dynamic>?) ?? const [];

    final revenueByLabel = <String, double>{
      for (final item in revenueLine)
        (item as Map<String, dynamic>)['label'].toString():
            ((item['value'] as num?)?.toDouble() ?? 0),
    };
    final profitByLabel = <String, double>{
      for (final item in profitBars)
        (item as Map<String, dynamic>)['label'].toString():
            ((item['value'] as num?)?.toDouble() ?? 0),
    };

    final labels = <String>{
      ...revenueByLabel.keys,
      ...profitByLabel.keys,
    }.toList();

    final chartPoints = labels
        .map(
          (label) => DashboardChartPointModel(
            label: label,
            revenue: revenueByLabel[label] ?? 0,
            profit: profitByLabel[label] ?? 0,
          ),
        )
        .toList();

    final topCategories = ((data['top_categories'] as List<dynamic>?) ?? const [])
        .map((item) => TopCategoryModel.fromJson(item as Map<String, dynamic>))
        .toList();

    final recentChanges = ((data['recent_changes'] as List<dynamic>?) ?? const [])
        .map((item) => RecentChangeModel.fromJson(item as Map<String, dynamic>))
        .toList();

    return DirectorDashboardModel(
      filters: DashboardQuery(
        organizationId: filters['organization_id'].toString(),
        storeId: filters['store_id']?.toString(),
        period: _parsePeriod(filters['period']?.toString()),
        from: _tryParseDate(filters['from']?.toString()),
        to: _tryParseDate(filters['to']?.toString()),
        date: _tryParseDate(filters['date']?.toString()),
      ),
      summary: DashboardSummaryModel.fromJson(
        data['summary'] as Map<String, dynamic>? ?? const {},
      ),
      chartPoints: chartPoints,
      topCategories: topCategories,
      recentChanges: recentChanges,
    );
  }

  static DateTime? _tryParseDate(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  static DashboardPeriod _parsePeriod(String? value) {
    switch (value) {
      case 'week':
        return DashboardPeriod.week;
      case 'month':
        return DashboardPeriod.month;
      case 'date':
        return DashboardPeriod.date;
      case 'custom':
        return DashboardPeriod.custom;
      case 'today':
      default:
        return DashboardPeriod.today;
    }
  }
}
