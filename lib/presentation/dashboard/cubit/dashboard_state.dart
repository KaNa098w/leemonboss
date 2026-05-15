import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import '../../../domain/entities/dashboard_period.dart';
import '../../../domain/entities/director_dashboard.dart';
import '../../../domain/entities/director_organization.dart';
import '../../../domain/entities/director_store.dart';

enum DashboardStatus { initial, loading, success, failure }

class DashboardState extends Equatable {
  const DashboardState({
    required this.status,
    required this.organizations,
    required this.period,
    this.selectedOrganization,
    this.selectedStore,
    this.dashboard,
    this.selectedDate,
    this.selectedRange,
    this.errorMessage,
  });

  factory DashboardState.initial() => DashboardState(
    status: DashboardStatus.initial,
    organizations: const [],
    period: DashboardPeriod.week,
    selectedDate: DateTime.now(),
    selectedRange: DateTimeRange(
      start: DateTime.now().subtract(const Duration(days: 6)),
      end: DateTime.now(),
    ),
  );

  final DashboardStatus status;
  final List<DirectorOrganization> organizations;
  final DirectorOrganization? selectedOrganization;
  final DirectorStore? selectedStore;
  final DashboardPeriod period;
  final DirectorDashboard? dashboard;
  final DateTime? selectedDate;
  final DateTimeRange? selectedRange;
  final String? errorMessage;

  List<DirectorStore> get availableStores =>
      selectedOrganization?.stores ?? const [];

  bool get isLoading => status == DashboardStatus.loading;

  DashboardState copyWith({
    DashboardStatus? status,
    List<DirectorOrganization>? organizations,
    DirectorOrganization? selectedOrganization,
    bool clearSelectedOrganization = false,
    DirectorStore? selectedStore,
    bool clearSelectedStore = false,
    DashboardPeriod? period,
    DirectorDashboard? dashboard,
    bool clearDashboard = false,
    DateTime? selectedDate,
    DateTimeRange? selectedRange,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DashboardState(
      status: status ?? this.status,
      organizations: organizations ?? this.organizations,
      selectedOrganization:
          clearSelectedOrganization
              ? null
              : (selectedOrganization ?? this.selectedOrganization),
      selectedStore:
          clearSelectedStore ? null : (selectedStore ?? this.selectedStore),
      period: period ?? this.period,
      dashboard: clearDashboard ? null : (dashboard ?? this.dashboard),
      selectedDate: selectedDate ?? this.selectedDate,
      selectedRange: selectedRange ?? this.selectedRange,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
    status,
    organizations,
    selectedOrganization,
    selectedStore,
    period,
    dashboard,
    selectedDate,
    selectedRange,
    errorMessage,
  ];
}
