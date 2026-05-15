// lib/presentation/dashboard/widgets/headers_filter.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/entities/dashboard_period.dart';
import 'date_range_button.dart';
import 'period_chip.dart';

class HeaderFilters extends StatelessWidget {
  const HeaderFilters({
    super.key,
    required this.period,
    required this.onPeriodChanged,
    required this.selectedRange,
    required this.onPickRange,
  });

  final DashboardPeriod period;
  final ValueChanged<DashboardPeriod> onPeriodChanged;
  final DateTimeRange? selectedRange;
  final VoidCallback onPickRange;

  @override
  Widget build(BuildContext context) {
    final formatter = DateFormat('dd.MM.yyyy');
    final rangeLabel =
        period == DashboardPeriod.custom && selectedRange != null
            ? '${formatter.format(selectedRange!.start)} - ${formatter.format(selectedRange!.end)}'
            : 'Выбрать дату';

    return Row(
      children: [
        Expanded(
          flex: 12,
          child: PeriodChip(
            label: DashboardPeriod.today.title,
            selected: period == DashboardPeriod.today,
            onTap: () => onPeriodChanged(DashboardPeriod.today),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          flex: 11,
          child: PeriodChip(
            label: DashboardPeriod.week.title,
            selected: period == DashboardPeriod.week,
            onTap: () => onPeriodChanged(DashboardPeriod.week),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          flex: 11,
          child: PeriodChip(
            label: DashboardPeriod.month.title,
            selected: period == DashboardPeriod.month,
            onTap: () => onPeriodChanged(DashboardPeriod.month),
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          flex: 22,
          child: DateRangeButton(
            label: rangeLabel,
            onTap: onPickRange,
            isActive: period == DashboardPeriod.custom,
          ),
        ),
      ],
    );
  }
}
