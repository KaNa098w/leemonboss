// lib/features/dashboard/profit_chart.dart

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:leemon_boss/presentation/dashboard/widgets/formaters.dart';
import 'package:intl/intl.dart';

import '../../../domain/entities/dashboard_chart_point.dart';
import '../../../domain/entities/dashboard_period.dart';

class ProfitChart extends StatelessWidget {
  const ProfitChart({super.key, required this.points, required this.period});

  final List<DashboardChartPoint> points;
  final DashboardPeriod period;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chartPoints = _normalizePoints(points, period);

    final maxRevenue = chartPoints
        .map((e) => e.revenue)
        .fold<double>(0, (p, e) => e > p ? e : p);

    const costColor = Color(0xFFBFC9C2);
    const profitColor = Colors.black;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: SizedBox(
          height: 300,
          child: BarChart(
            BarChartData(
              alignment: BarChartAlignment.spaceAround,
              maxY: maxRevenue == 0 ? 1 : maxRevenue * 1.2,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxRevenue == 0 ? 1 : maxRevenue / 4,
                getDrawingHorizontalLine:
                    (value) =>
                        FlLine(color: Colors.grey.shade300, strokeWidth: 1),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 56,
                    interval: maxRevenue == 0 ? 1 : maxRevenue / 4,
                    getTitlesWidget: (value, meta) {
                      if (value == 0) return const SizedBox.shrink();
                      return Text(
                        formatCurrencyShort(value),
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.black54,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= chartPoints.length) {
                        return const SizedBox.shrink();
                      }

                      final label = _formatAxisLabel(
                        chartPoints[i].label,
                        period,
                      );

                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: Colors.black87,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                handleBuiltInTouches: true,
                touchTooltipData: BarTouchTooltipData(
                  tooltipRoundedRadius: 12,
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  tooltipMargin: 8,
                  getTooltipColor:
                      (_) => theme.colorScheme.surface.withValues(alpha: 0.95),
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final point = chartPoints[groupIndex];
                    final label = _formatTooltipLabel(point.label, period);

                    final revenue = point.revenue;
                    final profit = point.profit;
                    final margin = revenue == 0 ? 0 : (profit / revenue * 100);

                    return BarTooltipItem(
                      '$label\n',
                      theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ) ??
                          const TextStyle(fontWeight: FontWeight.w600),
                      children: [
                        TextSpan(
                          text:
                              'Продажи: ${formatCurrencyShort(revenue)} ₸\nПрибыль: ${formatCurrencyShort(profit)} ₸ (${margin.toStringAsFixed(1)}%)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.black87,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              barGroups: List.generate(chartPoints.length, (index) {
                final point = chartPoints[index];
                final revenue = point.revenue;
                final profit = point.profit;
                final double cost = (revenue - profit).clamp(
                  0.0,
                  revenue,
                ); // себестоимость

                return BarChartGroupData(
                  x: index,
                  barRods: [
                    BarChartRodData(
                      toY: revenue,
                      width: 28,
                      borderRadius: BorderRadius.circular(8),
                      rodStackItems: [
                        BarChartRodStackItem(0, cost, costColor),
                        BarChartRodStackItem(cost, revenue, profitColor),
                      ],
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  List<DashboardChartPoint> _normalizePoints(
    List<DashboardChartPoint> source,
    DashboardPeriod period,
  ) {
    final sorted = [...source]..sort((a, b) {
      final aDate = DateTime.tryParse(a.label);
      final bDate = DateTime.tryParse(b.label);
      if (aDate == null || bDate == null) {
        return 0;
      }
      return aDate.compareTo(bDate);
    });

    final lastDate = _lastDate(sorted) ?? DateTime.now();
    if (sorted.isNotEmpty && _lastDate(sorted) == null) {
      return _takeLastFive(sorted);
    }

    final byBucket = <String, DashboardChartPoint>{};
    for (final point in sorted) {
      final date = DateTime.tryParse(point.label);
      if (date == null) {
        continue;
      }
      byBucket[_bucketKey(date, period)] = point;
    }

    final buckets = _expectedBuckets(lastDate, period);
    return [
      for (final date in buckets)
        DashboardChartPoint(
          label: _labelForBucket(date, period),
          revenue: byBucket[_bucketKey(date, period)]?.revenue ?? 0,
          profit: byBucket[_bucketKey(date, period)]?.profit ?? 0,
        ),
    ];
  }

  DateTime? _lastDate(List<DashboardChartPoint> points) {
    for (final point in points.reversed) {
      final date = DateTime.tryParse(point.label);
      if (date != null) {
        return date;
      }
    }
    return null;
  }

  List<DashboardChartPoint> _takeLastFive(List<DashboardChartPoint> points) {
    if (points.length <= 5) {
      return points;
    }
    return points.sublist(points.length - 5);
  }

  List<DateTime> _expectedBuckets(DateTime lastDate, DashboardPeriod period) {
    switch (period) {
      case DashboardPeriod.week:
        final weekStart = _startOfWeek(lastDate);
        return [
          for (var i = 4; i >= 0; i--)
            weekStart.subtract(Duration(days: i * 7)),
        ];
      case DashboardPeriod.month:
        final monthStart = DateTime(lastDate.year, lastDate.month);
        return [for (var i = 4; i >= 0; i--) _addMonths(monthStart, -i)];
      case DashboardPeriod.today:
      case DashboardPeriod.date:
      case DashboardPeriod.custom:
        final day = DateTime(lastDate.year, lastDate.month, lastDate.day);
        return [for (var i = 4; i >= 0; i--) day.subtract(Duration(days: i))];
    }
  }

  String _bucketKey(DateTime date, DashboardPeriod period) {
    switch (period) {
      case DashboardPeriod.week:
        final start = _startOfWeek(date);
        return _dateKey(start);
      case DashboardPeriod.month:
        return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
      case DashboardPeriod.today:
      case DashboardPeriod.date:
      case DashboardPeriod.custom:
        return _dateKey(date);
    }
  }

  String _labelForBucket(DateTime date, DashboardPeriod period) {
    switch (period) {
      case DashboardPeriod.month:
        return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-01';
      case DashboardPeriod.week:
      case DashboardPeriod.today:
      case DashboardPeriod.date:
      case DashboardPeriod.custom:
        return _dateKey(date);
    }
  }

  String _dateKey(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  DateTime _startOfWeek(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  DateTime _addMonths(DateTime value, int months) {
    return DateTime(value.year, value.month + months, value.day);
  }

  String _formatAxisLabel(String value, DashboardPeriod period) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return value;
    }
    switch (period) {
      case DashboardPeriod.month:
        return DateFormat('MMM', 'ru_RU').format(parsed.toLocal());
      case DashboardPeriod.week:
        return _formatWeekRange(parsed);
      case DashboardPeriod.today:
      case DashboardPeriod.date:
      case DashboardPeriod.custom:
        return DateFormat('d MMM', 'ru_RU').format(parsed.toLocal());
    }
  }

  String _formatTooltipLabel(String value, DashboardPeriod period) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return value;
    }
    switch (period) {
      case DashboardPeriod.month:
        return DateFormat('MMMM yyyy', 'ru_RU').format(parsed.toLocal());
      case DashboardPeriod.week:
        return 'Неделя ${_formatWeekRange(parsed)}';
      case DashboardPeriod.today:
      case DashboardPeriod.date:
      case DashboardPeriod.custom:
        return DateFormat('d MMMM yyyy', 'ru_RU').format(parsed.toLocal());
    }
  }

  String _formatWeekRange(DateTime start) {
    final end = start.add(const Duration(days: 6));
    final startLocal = start.toLocal();
    final endLocal = end.toLocal();
    final dayFormatter = DateFormat('d', 'ru_RU');
    return '${dayFormatter.format(startLocal)} - ${dayFormatter.format(endLocal)}';
  }
}
