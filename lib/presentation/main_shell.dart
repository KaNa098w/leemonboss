import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:leemon_boss/presentation/dashboard/dashboard_page.dart';
import 'package:leemon_boss/presentation/leemon_bottom_nav.dart';
import '../core/di/injection.dart';
import '../core/network/api_environment_service.dart';
import '../data/datasources/local/organization_selection_local_data_source.dart';
import '../domain/entities/director_store.dart';
import '../domain/entities/director_user.dart';
import 'dashboard/cubit/dashboard_cubit.dart';
import 'dashboard/cubit/dashboard_state.dart';
import 'director_sections/director_section_page.dart';
import 'profile/profile_page.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.user});

  final DirectorUser user;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  final _storePickerKey = GlobalKey();
  late final DashboardCubit _dashboardCubit;

  @override
  void initState() {
    super.initState();
    _dashboardCubit = DashboardCubit(
      organizationSelection: OrganizationSelectionLocalDataSource(
        getIt(),
        scope:
            '${getIt<ApiEnvironmentService>().current.key}:${widget.user.id}',
      ),
      getDirectorFiltersUseCase: getIt(),
      getDirectorDashboardUseCase: getIt(),
    )..load();
  }

  @override
  void dispose() {
    _dashboardCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: 52,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        title: BlocBuilder<DashboardCubit, DashboardState>(
          bloc: _dashboardCubit,
          builder: (context, state) {
            final label =
                state.selectedStore?.name ??
                state.selectedOrganization?.name ??
                'Выберите организацию';
            return InkWell(
              key: _storePickerKey,
              borderRadius: BorderRadius.circular(12),
              onTap:
                  state.organizations.isEmpty
                      ? null
                      : () => _showStorePicker(context, state),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(
                          color: const Color(0xFF202124),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: Color(0xFF202124),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder:
                        (_) => ProfilePage(
                          user: widget.user,
                          dashboardCubit: _dashboardCubit,
                        ),
                  ),
                );
              },
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 26,
                  color: Color(0xFF111111),
                ),
              ),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE5E5E5)),
        ),
      ),
      body: BlocBuilder<DashboardCubit, DashboardState>(
        bloc: _dashboardCubit,
        builder: (context, state) {
          final selectedStore = state.selectedStore;
          final selectedOrganization = state.selectedOrganization;
          final pages = [
            BlocProvider.value(
              value: _dashboardCubit,
              child: const DashboardPage(),
            ),
            DirectorSectionPage(
              section: DirectorSection.cash,
              selectedOrganization: selectedOrganization,
              selectedStore: selectedStore,
            ),
            DirectorSectionPage(
              section: DirectorSection.checks,
              selectedOrganization: selectedOrganization,
              selectedStore: selectedStore,
            ),
            DirectorSectionPage(
              section: DirectorSection.warehouse,
              selectedOrganization: selectedOrganization,
              selectedStore: selectedStore,
            ),
          ];
          return IndexedStack(index: _currentIndex, children: pages);
        },
      ),
      bottomNavigationBar: LeemonBottomNav(
        currentIndex: _currentIndex,
        onChanged: (index) {
          setState(() => _currentIndex = index);
        },
      ),
    );
  }

  RelativeRect? _menuPosition(BuildContext context, GlobalKey key) {
    final buttonContext = key.currentContext;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    final buttonBox = buttonContext?.findRenderObject() as RenderBox?;

    if (buttonBox == null || overlay == null) return null;

    final buttonTopLeft = buttonBox.localToGlobal(
      Offset.zero,
      ancestor: overlay,
    );
    final buttonBottomRight = buttonBox.localToGlobal(
      buttonBox.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    return RelativeRect.fromLTRB(
      buttonTopLeft.dx,
      buttonBottomRight.dy + 4,
      overlay.size.width - buttonBottomRight.dx,
      overlay.size.height - buttonBottomRight.dy,
    );
  }

  Future<void> _showStorePicker(
    BuildContext context,
    DashboardState state,
  ) async {
    final stores =
        state.selectedOrganization?.stores ?? const <DirectorStore>[];
    final position = _menuPosition(context, _storePickerKey);
    if (position == null) return;

    final selection = await showMenu<_StorePickerSelection>(
      context: context,
      position: position,
      color: Colors.white,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      items: [
        _storeMenuItem(
          context,
          label: state.selectedOrganization?.name ?? 'Выберите организацию',
          selected: state.selectedStore == null,
          value: const _StorePickerSelection.all(),
        ),
        ...stores.map(
          (store) => _storeMenuItem(
            context,
            label: store.name,
            selected: state.selectedStore?.id == store.id,
            value: _StorePickerSelection.store(store),
          ),
        ),
      ],
    );

    if (!mounted) return;
    if (selection == null) return;
    if (selection.store != null) {
      await _dashboardCubit.selectStore(selection.store);
    } else {
      await _dashboardCubit.selectStore(null);
    }
  }

  PopupMenuEntry<_StorePickerSelection> _storeMenuItem(
    BuildContext context, {
    required String label,
    required bool selected,
    required _StorePickerSelection value,
  }) {
    return PopupMenuItem<_StorePickerSelection>(
      value: value,
      height: 54,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xFF202124),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (selected)
            const Icon(Icons.check_rounded, color: Color(0xFF173729)),
        ],
      ),
    );
  }
}

class _StorePickerSelection {
  const _StorePickerSelection.all() : store = null;

  const _StorePickerSelection.store(this.store);

  final DirectorStore? store;
}
