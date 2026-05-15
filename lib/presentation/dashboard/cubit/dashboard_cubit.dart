import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/error/app_exception.dart';
import '../../../domain/entities/dashboard_period.dart';
import '../../../domain/entities/dashboard_query.dart';
import '../../../domain/entities/director_organization.dart';
import '../../../domain/entities/director_store.dart';
import '../../../domain/usecases/get_director_dashboard_use_case.dart';
import '../../../domain/usecases/get_director_filters_use_case.dart';
import 'dashboard_state.dart';

class DashboardCubit extends Cubit<DashboardState> {
  DashboardCubit({
    required GetDirectorFiltersUseCase getDirectorFiltersUseCase,
    required GetDirectorDashboardUseCase getDirectorDashboardUseCase,
  }) : _getDirectorFiltersUseCase = getDirectorFiltersUseCase,
       _getDirectorDashboardUseCase = getDirectorDashboardUseCase,
       super(DashboardState.initial());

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

      final selectedOrganization = _resolveDefaultOrganization(organizations);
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
      debugPrint(
        'Dashboard loaded: revenue=${dashboard.summary.revenue}, '
        'profit=${dashboard.summary.profit}, '
        'points=${dashboard.chartPoints.length}, '
        'categories=${dashboard.topCategories.length}',
      );
      emit(
        state.copyWith(status: DashboardStatus.success, dashboard: dashboard),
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
