import 'package:flutter/material.dart';
import 'package:leemon_boss/presentation/dashboard/widgets/formaters.dart';
import '../../../domain/entities/dashboard_summary.dart';

class SummaryGrid extends StatelessWidget {
  const SummaryGrid({super.key, required this.summary});

  final DashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final cards = [
      MetricCardConfig(
        title: 'Выручка',
        value: '${formatWithSpaces(summary.revenue)} ₸',
        icon: Icons.trending_up_rounded,
        color: const Color(0xFF244D3E),
      ),
      MetricCardConfig(
        title: 'Прибыль',
        value: '${formatWithSpaces(summary.profit)} ₸',
        icon: Icons.bar_chart_rounded,
        color: const Color(0xFFB58840),
      ),
      MetricCardConfig(
        title: 'Чеки',
        value: formatWithSpaces(summary.checksCount),
        icon: Icons.receipt_long_rounded,
        color: const Color(0xFF1C2B23),
      ),
      MetricCardConfig(
        title: 'Средний чек',
        value: '${formatWithSpaces(summary.averageCheck)} ₸',
        icon: Icons.payments_outlined,
        color: const Color(0xFF4E6A5C),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 700;
        final crossAxisCount = isWide ? 3 : 2;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: 142,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemBuilder: (context, index) {
            return MetricCard(config: cards[index]);
          },
        );
      },
    );
  }
}

class MetricCardConfig {
  MetricCardConfig({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
}

class MetricCard extends StatelessWidget {
  const MetricCard({super.key, required this.config});

  final MetricCardConfig config;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: config.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(config.icon, size: 22, color: config.color),
            ),
            const Spacer(),
            Text(
              config.title,
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF66766D),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              config.value,
              style: theme.textTheme.titleMedium?.copyWith(
                color: const Color(0xFF183124),
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
