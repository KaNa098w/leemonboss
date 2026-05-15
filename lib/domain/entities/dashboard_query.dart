import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';
import 'dashboard_period.dart';

class DashboardQuery extends Equatable {
  const DashboardQuery({
    required this.organizationId,
    required this.period,
    this.storeId,
    this.date,
    this.from,
    this.to,
  });

  final String organizationId;
  final String? storeId;
  final DashboardPeriod period;
  final DateTime? date;
  final DateTime? from;
  final DateTime? to;

  Map<String, dynamic> toQueryParameters() {
    final formatter = DateFormat('yyyy-MM-dd');
    return {
      'organization_id': organizationId,
      if (storeId != null && storeId!.isNotEmpty) 'store_id': storeId,
      'period': period.queryValue,
      if (period == DashboardPeriod.date && date != null)
        'date': formatter.format(date!),
      if (period == DashboardPeriod.custom && from != null)
        'from': formatter.format(from!),
      if (period == DashboardPeriod.custom && to != null)
        'to': formatter.format(to!),
    };
  }

  DashboardQuery copyWith({
    String? organizationId,
    String? storeId,
    bool clearStoreId = false,
    DashboardPeriod? period,
    DateTime? date,
    bool clearDate = false,
    DateTime? from,
    bool clearFrom = false,
    DateTime? to,
    bool clearTo = false,
  }) {
    return DashboardQuery(
      organizationId: organizationId ?? this.organizationId,
      storeId: clearStoreId ? null : (storeId ?? this.storeId),
      period: period ?? this.period,
      date: clearDate ? null : (date ?? this.date),
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
    );
  }

  @override
  List<Object?> get props => [organizationId, storeId, period, date, from, to];
}
