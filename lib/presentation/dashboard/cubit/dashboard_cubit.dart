import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/error/app_exception.dart';
import '../../../data/datasources/local/organization_selection_local_data_source.dart';
import '../../../domain/entities/dashboard_chart_point.dart';
import '../../../domain/entities/dashboard_period.dart';
import '../../../domain/entities/dashboard_query.dart';
import '../../../domain/entities/director_dashboard.dart';
import '../../../domain/entities/director_organization.dart';
import '../../../domain/entities/director_store.dart';
import '../../../domain/usecases/get_director_dashboard_use_case.dart';
import '../../../domain/usecases/get_director_filters_use_case.dart';
import 'dashboard_state.dart';

class DashboardCubit extends Cubit<DashboardState> {
  DashboardCubit({
    required OrganizationSelectionLocalDataSource organizationSelection,
    required GetDirectorFiltersUseCase getDirectorFiltersUseCase,
    required GetDirectorDashboardUseCase getDirectorDashboardUseCase,
  }) : _organizationSelection = organizationSelection,
       _getDirectorFiltersUseCase = getDirectorFiltersUseCase,
       _getDirectorDashboardUseCase = getDirectorDashboardUseCase,
       super(DashboardState.initial());

  final OrganizationSelectionLocalDataSource _organizationSelection;
  final GetDirectorFiltersUseCase _getDirectorFiltersUseCase;
  final GetDirectorDashboardUseCase _getDirectorDashboardUseCase;

  Future<void> load() async {
    emit(state.copyWith(status: DashboardStatus.loading, clearError: true));
    try {
      final organizations = await _getDirectorFiltersUseCase();
      debugPrint('Director filters response parsed: ${organizations.length}');
      if (organizations.isEmpty) {
        emit(
          state.copyWith(
            status: DashboardStatus.failure,
            errorMessage: 'Нет доступных организаций для этого пользователя.',
          ),
        );
        return;
      }

      final savedOrganizationId = await _organizationSelection.read();
      if (isClosed) return;
      final selectedOrganization = organizations.firstWhere(
        (organization) => organization.id == savedOrganizationId,
        orElse: () => _resolveDefaultOrganization(organizations),
      );
      debugPrint(
        'Director filters loaded: organizations=${organizations.length}, '
        'stores=${selectedOrganization.stores.length}, '
        'selectedOrganization=${selectedOrganization.id}',
      );
      emit(
        state.copyWith(
          organizations: organizations,
          selectedOrganization: selectedOrganization,
          clearSelectedStore: true,
          period: DashboardPeriod.week,
          selectedDate: DateTime.now(),
          selectedRange: DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 6)),
            end: DateTime.now(),
          ),
        ),
      );

      await _loadDashboard(organizationOverride: selectedOrganization);
    } on AppException catch (exception) {
      debugPrint(
        'Dashboard load AppException: ${exception.message} '
        'statusCode=${exception.statusCode}',
      );
      emit(
        state.copyWith(
          status: DashboardStatus.failure,
          errorMessage: exception.message,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Dashboard load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      emit(
        state.copyWith(
          status: DashboardStatus.failure,
          errorMessage: 'Не удалось загрузить dashboard: $error',
        ),
      );
    }
  }

  Future<void> selectOrganization(DirectorOrganization organization) async {
    emit(
      state.copyWith(
        selectedOrganization: organization,
        clearSelectedStore: true,
        clearError: true,
      ),
    );
    await _organizationSelection.save(organization.id);
    if (isClosed) return;
    await _loadDashboard();
  }

  Future<void> selectStore(DirectorStore? store) async {
    emit(
      state.copyWith(
        selectedStore: store,
        clearSelectedStore: store == null,
        clearError: true,
      ),
    );
    await _loadDashboard();
  }

  Future<void> selectPeriod(DashboardPeriod period) async {
    final now = DateTime.now();
    emit(
      state.copyWith(
        period: period,
        selectedDate:
            period == DashboardPeriod.date ? (state.selectedDate ?? now) : now,
        selectedRange:
            period == DashboardPeriod.custom
                ? (state.selectedRange ??
                    DateTimeRange(
                      start: now.subtract(const Duration(days: 6)),
                      end: now,
                    ))
                : state.selectedRange,
        clearError: true,
      ),
    );
    await _loadDashboard();
  }

  Future<void> selectDate(DateTime date) async {
    emit(
      state.copyWith(
        period: DashboardPeriod.date,
        selectedDate: date,
        clearError: true,
      ),
    );
    await _loadDashboard();
  }

  Future<void> selectRange(DateTimeRange range) async {
    emit(
      state.copyWith(
        period: DashboardPeriod.custom,
        selectedRange: range,
        clearError: true,
      ),
    );
    await _loadDashboard();
  }

  Future<void> refresh() => _loadDashboard();

  Future<void> _loadDashboard({
    DirectorOrganization? organizationOverride,
  }) async {
    final organization = organizationOverride ?? state.selectedOrganization;
    if (organization == null) {
      debugPrint('Dashboard skipped: selected organization is null');
      return;
    }

    emit(state.copyWith(status: DashboardStatus.loading, clearError: true));

    try {
      final query = DashboardQuery(
        organizationId: organization.id,
        storeId: state.selectedStore?.id,
        period: state.period,
        date: state.period == DashboardPeriod.date ? state.selectedDate : null,
        from:
            state.period == DashboardPeriod.custom
                ? state.selectedRange?.start
                : null,
        to:
            state.period == DashboardPeriod.custom
                ? state.selectedRange?.end
                : null,
      );

      debugPrint('Dashboard query: ${query.toQueryParameters()}');
      final dashboard = await _getDirectorDashboardUseCase(query);
      final chartPoints = await _loadChartPoints(
        organizationId: organization.id,
        storeId: state.selectedStore?.id,
        period: state.period,
        fallback: dashboard.chartPoints,
      );
      final dashboardWithChart = DirectorDashboard(
        filters: dashboard.filters,
        summary: dashboard.summary,
        chartPoints: chartPoints,
        topCategories: dashboard.topCategories,
        recentChanges: dashboard.recentChanges,
      );
      debugPrint(
        'Dashboard loaded: revenue=${dashboard.summary.revenue}, '
        'profit=${dashboard.summary.profit}, '
        'points=${chartPoints.length}, '
        'categories=${dashboard.topCategories.length}',
      );
      emit(
        state.copyWith(
          status: DashboardStatus.success,
          dashboard: dashboardWithChart,
        ),
      );
    } on AppException catch (exception) {
      debugPrint(
        'Dashboard request AppException: ${exception.message} '
        'statusCode=${exception.statusCode}',
      );
      emit(
        state.copyWith(
          status: DashboardStatus.failure,
          errorMessage: exception.message,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('Dashboard request failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      emit(
        state.copyWith(
          status: DashboardStatus.failure,
          errorMessage: 'Не удалось обновить dashboard: $error',
        ),
      );
    }
  }

  DateTime _addMonths(DateTime value, int months) {
    return DateTime(value.year, value.month + months, value.day);
  }

  Future<List<DashboardChartPoint>> _loadChartPoints({
    required String organizationId,
    required String? storeId,
    required DashboardPeriod period,
    required List<DashboardChartPoint> fallback,
  }) async {
    final ranges = _chartBucketsForPeriod(period);
    if (ranges == null) {
      return fallback;
    }

    final points = <DashboardChartPoint>[];
    for (final range in ranges) {
      final query = DashboardQuery(
        organizationId: organizationId,
        storeId: storeId,
        period: DashboardPeriod.custom,
        from: range.start,
        to: range.end,
      );
      final dashboard = await _getDirectorDashboardUseCase(query);
      points.add(
        DashboardChartPoint(
          label: _dateKey(range.start),
          revenue: dashboard.summary.revenue,
          profit: dashboard.summary.profit,
        ),
      );
    }
    return points;
  }

  List<DateTimeRange>? _chartBucketsForPeriod(DashboardPeriod period) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case DashboardPeriod.today:
        return [
          for (var i = 4; i >= 0; i--)
            DateTimeRange(
              start: today.subtract(Duration(days: i)),
              end: today.subtract(Duration(days: i)),
            ),
        ];
      case DashboardPeriod.week:
        final weekStart = today.subtract(Duration(days: today.weekday - 1));
        return [
          for (var i = 4; i >= 0; i--)
            DateTimeRange(
              start: weekStart.subtract(Duration(days: i * 7)),
              end: weekStart
                  .subtract(Duration(days: i * 7))
                  .add(const Duration(days: 6)),
            ),
        ];
      case DashboardPeriod.month:
        final monthStart = DateTime(today.year, today.month);
        return [
          for (var i = 4; i >= 0; i--)
            DateTimeRange(
              start: _addMonths(monthStart, -i),
              end: DateTime(
                _addMonths(monthStart, -i).year,
                _addMonths(monthStart, -i).month + 1,
                0,
              ),
            ),
        ];
      case DashboardPeriod.date:
      case DashboardPeriod.custom:
        return null;
    }
  }

  String _dateKey(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  DirectorOrganization _resolveDefaultOrganization(
    List<DirectorOrganization> organizations,
  ) {
    for (final organization in organizations) {
      if (organization.isActive) {
        return organization;
      }
    }
    return organizations.first;
  }
}
