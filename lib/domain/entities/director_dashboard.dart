import 'package:equatable/equatable.dart';
import 'dashboard_chart_point.dart';
import 'dashboard_query.dart';
import 'dashboard_summary.dart';
import 'recent_change.dart';
import 'top_category.dart';

class DirectorDashboard extends Equatable {
  const DirectorDashboard({
    required this.filters,
    required this.summary,
    required this.chartPoints,
    required this.topCategories,
    required this.recentChanges,
  });

  final DashboardQuery filters;
  final DashboardSummary summary;
  final List<DashboardChartPoint> chartPoints;
  final List<TopCategory> topCategories;
  final List<RecentChange> recentChanges;

  @override
  List<Object?> get props => [
        filters,
        summary,
        chartPoints,
        topCategories,
        recentChanges,
      ];
}
