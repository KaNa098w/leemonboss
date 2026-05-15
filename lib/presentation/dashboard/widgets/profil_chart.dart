// lib/features/dashboard/profit_chart.dart

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:leemon_boss/presentation/dashboard/widgets/formaters.dart';

import '../../../domain/entities/dashboard_chart_point.dart';
import 'empty_stub.dart';

class ProfitChart extends StatelessWidget {
  const ProfitChart({super.key, required this.points});

  final List<DashboardChartPoint> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (points.isEmpty) {
      return const EmptyStub();
    }

    final maxRevenue = points
        .map((e) => e.revenue)
        .fold<double>(0, (p, e) => e > p ? e : p);

    const costColor = Color(0xFFBFC9C2);
    const profitColor = Color(0xFF173729);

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
                      if (i < 0 || i >= points.length) {
                        return const SizedBox.shrink();
                      }
                      if (!shouldShowChartAxisLabel(
                        index: i,
                        total: points.length,
                      )) {
                        return const SizedBox.shrink();
                      }

                      final label = formatChartAxisLabel(points[i].label);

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
                    final point = points[groupIndex];
                    final label = formatChartTooltipLabel(point.label);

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
              barGroups: List.generate(points.length, (index) {
                final point = points[index];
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
                      width: 18,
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
}
