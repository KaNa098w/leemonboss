import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../domain/entities/dashboard_period.dart';
import '../widgets/classic_date_picker_theme.dart';
import 'cubit/dashboard_cubit.dart';
import 'cubit/dashboard_state.dart';
import 'widgets/changes_most_list.dart';
import 'widgets/headers_filter.dart';
import 'widgets/profil_chart.dart';
import 'widgets/revenue_chart.dart';
import 'widgets/summary_grid.dart';
import 'widgets/top_items_list.dart';

import '../../core/theme/app_colors.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Theme(
      data: theme.copyWith(
        cardTheme: theme.cardTheme.copyWith(
          color: const Color(0xFFF1F1F1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          elevation: 0,
          margin: EdgeInsets.zero,
        ),
      ),
      child: ColoredBox(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: BlocBuilder<DashboardCubit, DashboardState>(
            builder: (context, state) {
              return RefreshIndicator(
                color: AppColors.primary,
                onRefresh: context.read<DashboardCubit>().refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  children: [
                    if (state.organizations.isNotEmpty) ...[
                      HeaderFilters(
                        period: state.period,
                        onPeriodChanged:
                            (period) => context
                                .read<DashboardCubit>()
                                .selectPeriod(period),
                        selectedRange: state.selectedRange,
                        onPickRange: () => _pickRange(context),
                      ),
                      const SizedBox(height: 18),
                    ],
                    if (state.isLoading && state.dashboard == null) ...[
                      const SizedBox(height: 32),
                      const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF173729),
                        ),
                      ),
                    ] else if (state.dashboard != null) ...[
                      if (state.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: LinearProgressIndicator(
                            color: Color(0xFF173729),
                            backgroundColor: Color(0xFFE3E8E4),
                          ),
                        ),
                      SummaryGrid(summary: state.dashboard!.summary),
                      const SizedBox(height: 24),
                      const _SectionTitle(
                        title: 'Прибыль',
                        subtitle: 'Прибыль и себестоимость по дням',
                      ),
                      const SizedBox(height: 12),
                      ProfitChart(
                        points: state.dashboard!.chartPoints,
                        period: state.period,
                      ),
                      const SizedBox(height: 24),
                      const _SectionTitle(
                        title: 'Выручка',
                        subtitle: 'Динамика продаж за выбранный период',
                      ),
                      const SizedBox(height: 12),
                      RevenueChart(
                        points: state.dashboard!.chartPoints,
                        period: state.period,
                      ),
                      const SizedBox(height: 24),
                      const _SectionTitle(
                        title: 'Топ категорий',
                        subtitle: 'Категории с наибольшей выручкой',
                      ),
                      const SizedBox(height: 12),
                      TopItemsList(items: state.dashboard!.topCategories),
                      const SizedBox(height: 24),
                      const _SectionTitle(
                        title: 'Последние изменения',
                        subtitle: 'Свежие операции по данным синхронизации',
                      ),
                      const SizedBox(height: 12),
                      ChangesMockList(items: state.dashboard!.recentChanges),
                    ] else if (state.errorMessage != null &&
                        state.organizations.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      _DashboardErrorCard(
                        message: state.errorMessage!,
                        onRetry: () => context.read<DashboardCubit>().refresh(),
                      ),
                    ] else if (state.errorMessage != null) ...[
                      const SizedBox(height: 24),
                      _ErrorCard(
                        message: state.errorMessage!,
                        onRetry: () => context.read<DashboardCubit>().load(),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _pickRange(BuildContext context) async {
    final cubit = context.read<DashboardCubit>();
    final state = cubit.state;
    final now = DateTime.now();
    var cleared = false;
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      initialDateRange: state.selectedRange,
      builder: (context, child) {
        final themedChild = classicDatePickerThemeBuilder(context, child);
        return Stack(
          children: [
            themedChild,
            Positioned(
              left: 28,
              bottom: 22 + MediaQuery.viewInsetsOf(context).bottom,
              child: SafeArea(
                child: FilledButton(
                  onPressed: () {
                    cleared = true;
                    Navigator.of(context).pop();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF1F1F1),
                    foregroundColor: const Color(0xFF202124),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: const BorderSide(color: Color(0xFFD8D8D8)),
                    ),
                  ),
                  child: const Text('Очистить'),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (result != null && context.mounted) {
      await cubit.selectRange(result);
    } else if (cleared && context.mounted) {
      await cubit.selectPeriod(DashboardPeriod.week);
    }
  }
}

class _DashboardErrorCard extends StatelessWidget {
  const _DashboardErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFECE4CC),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.insights_rounded,
                color: Color(0xFF173729),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Не удалось загрузить статистику',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF183124),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Организации и магазины загружены, но запрос dashboard вернул ошибку.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF66766D),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF8A6A33),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Проверить статистику'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            color: Colors.black,
            fontSize: 20,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: const Color(0xFF66766D),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Не удалось загрузить данные',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: const Color(0xFF183124),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF6E5D55)),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: onRetry, child: const Text('Повторить')),
          ],
        ),
      ),
    );
  }
}
