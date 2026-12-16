// lib/features/dashboard/revenue_chart.dart

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:leemon_boss/presentation/dashboard/widgets/formaters.dart';

import '../../../core/theme/app_colors.dart';
import '../../../domain/entities/dashboard_chart_point.dart';
import '../../../domain/entities/dashboard_period.dart';
import 'empty_stub.dart';

class RevenueChart extends StatelessWidget {
  const RevenueChart({super.key, required this.points, required this.period});

  final List<DashboardChartPoint> points;
  final DashboardPeriod period;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (points.isEmpty) {
      return const EmptyStub();
    }

    final maxRevenue = points
        .map((e) => e.revenue)
        .fold<double>(0, (p, e) => e > p ? e : p);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: SizedBox(
          height: 260,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: (points.length - 1).toDouble(),
              minY: 0,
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
                    reservedSize: 60,
                    interval: maxRevenue == 0 ? 1 : maxRevenue / 4,
                    getTitlesWidget: (value, meta) {
                      if (value == 0) return const SizedBox.shrink();
                      return Text(
                        formatWithSpaces(value),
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
                      // игнорируем нецелые значения
                      if (value % 1 != 0) {
                        return const SizedBox.shrink();
                      }

                      final i = value.toInt();
                      if (i < 0 || i >= points.length) {
                        return const SizedBox.shrink();
                      }
                      if (!shouldShowChartAxisLabel(
                        index: i,
                        total: points.length,
                      )) {
                        return const SizedBox.shrink();
                      }

                      final label =
                          period == DashboardPeriod.week
                              ? _formatWeekRange(points[i].label)
                              : formatChartAxisLabel(points[i].label);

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
              lineTouchData: LineTouchData(
                enabled: true,
                touchTooltipData: LineTouchTooltipData(
                  tooltipRoundedRadius: 12,
                  tooltipPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  tooltipMargin: 8,
                  getTooltipColor:
                      (_) => theme.colorScheme.surface.withValues(alpha: 0.95),
                  getTooltipItems: (touchedSpots) {
                    return touchedSpots.map((barSpot) {
                      final index = barSpot.spotIndex;
                      final point = points[index];
                      final label = formatChartTooltipLabel(point.label);
                      final revenue = point.revenue;

                      return LineTooltipItem(
                        '$label\n',
                        theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ) ??
                            const TextStyle(fontWeight: FontWeight.w600),
                        children: [
                          TextSpan(
                            text: 'Выручка: ${formatWithSpaces(revenue)} ₸',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.black87,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      );
                    }).toList();
                  },
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: List.generate(
                    points.length,
                    (i) => FlSpot(i.toDouble(), points[i].revenue),
                  ),
                  isCurved: true,
                  color: AppColors.primary,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  dotData: FlDotData(show: true),
                  belowBarData: BarAreaData(
                    show: true,
                    color: AppColors.primary.withValues(alpha: 0.08),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatWeekRange(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return value;
    }
    final end = parsed.add(const Duration(days: 6));
    return '${parsed.day} - ${end.day}';
  }
}
