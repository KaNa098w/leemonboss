import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import '../../core/di/injection.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../data/datasources/local/auth_local_data_source.dart';
import '../../data/datasources/remote/director_dashboard_remote_data_source.dart';
import '../../domain/entities/director_organization.dart';
import '../../domain/entities/director_pos.dart';
import '../../domain/entities/director_store.dart';
import '../dashboard/widgets/formaters.dart';
import '../widgets/barcode_scanner_page.dart';
import '../widgets/blue_filter_button.dart';
import '../widgets/classic_date_picker_theme.dart';

import '../../core/theme/app_colors.dart';
import 'inventory_page.dart';
import 'supply_page.dart';

enum DirectorSection { cash, checks, warehouse }

class DirectorSectionPage extends StatefulWidget {
  const DirectorSectionPage({
    super.key,
    required this.section,
    this.selectedOrganization,
    this.selectedStore,
  });

  final DirectorSection section;
  final DirectorOrganization? selectedOrganization;
  final DirectorStore? selectedStore;

  @override
  State<DirectorSectionPage> createState() => _DirectorSectionPageState();
}

class _DirectorSectionPageState extends State<DirectorSectionPage> {
  static const _warehousePerPage = 15;

  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _filtersDataSource = getIt<DirectorDashboardRemoteDataSource>();
  final _dateFormatter = DateFormat('yyyy-MM-dd');
  final _paymentDateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');
  final _checksSearchController = TextEditingController();
  final _warehouseSearchController = TextEditingController();
  final _sectionScrollController = ScrollController();

  bool _isLoading = true;
  bool _isSubmittingPayment = false;
  bool _isLoadingWarehouseMore = false;
  bool _showPayments = true;
  _PaymentKind? _preparingPaymentKind;
  String? _loadingSaleId;
  String? _expandedSaleId;
  String? _errorMessage;
  String _checksSearch = '';
  String _warehouseSearch = '';
  int _warehousePage = 1;
  int _warehouseCachedPage = 1;
  Map<String, Map<String, dynamic>> _saleDetails = const {};
  Map<String, String> _saleDetailErrors = const {};
  List<DirectorOrganization> _organizations = const [];
  DirectorOrganization? _selectedOrganization;
  DirectorStore? _selectedStore;
  String? _selectedCashPosId;
  DateTimeRange _range = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 6)),
    end: DateTime.now(),
  );
  _SectionPayload? _payload;
  _SectionPayload? _checksCachedPayload;
  _SectionPayload? _warehouseCachedPayload;

  @override
  void initState() {
    super.initState();
    _sectionScrollController.addListener(_handleSectionScroll);
    _load();
  }

  void _handleSectionScroll() {
    if (widget.section != DirectorSection.warehouse ||
        !_sectionScrollController.hasClients) {
      return;
    }
    final position = _sectionScrollController.position;
    if (position.extentAfter < 320) {
      _loadMoreWarehouse();
    }
  }

  @override
  void dispose() {
    _checksSearchController.dispose();
    _warehouseSearchController.dispose();
    _sectionScrollController
      ..removeListener(_handleSectionScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DirectorSectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.section != widget.section) {
      _load();
    } else if (oldWidget.selectedOrganization?.id !=
        widget.selectedOrganization?.id) {
      _selectedOrganization = widget.selectedOrganization;
      _selectedStore = widget.selectedStore;
      _selectedCashPosId = null;
      _resetChecksSearchCache();
      _resetWarehouseSearchCache();
      _load(reloadFilters: false);
    } else if (oldWidget.selectedStore?.id != widget.selectedStore?.id) {
      _selectedStore = widget.selectedStore;
      _selectedCashPosId = null;
      _resetChecksSearchCache();
      _resetWarehouseSearchCache();
      _load(reloadFilters: false);
    }
  }

  Future<void> _load({bool reloadFilters = true}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _warehousePage = 1;
      _isLoadingWarehouseMore = false;
      if (widget.section == DirectorSection.checks) {
        _saleDetails = const {};
        _saleDetailErrors = const {};
        _loadingSaleId = null;
        _expandedSaleId = null;
      }
    });

    try {
      final token = await _requireToken();
      var organization = widget.selectedOrganization ?? _selectedOrganization;

      if (reloadFilters || _organizations.isEmpty || organization == null) {
        final organizations = await _filtersDataSource.getFilters(token);
        if (organizations.isEmpty) {
          throw const AppException(
            message: 'Нет доступных организаций для этого пользователя.',
          );
        }

        organization =
            widget.selectedOrganization ??
            _resolveDefaultOrganization(organizations);
        _organizations = organizations;
        _selectedOrganization = organization;
      }
      _selectedOrganization = organization;
      _selectedStore = widget.selectedStore;

      final payload = await _loadPayload(
        token: token,
        organization: organization,
      );
      if (!mounted) {
        return;
      }

      setState(() {
        _payload = payload;
        if (widget.section == DirectorSection.checks && _checksSearch.isEmpty) {
          _checksCachedPayload = payload;
        }
        if (widget.section == DirectorSection.warehouse &&
            _warehouseSearch.isEmpty) {
          _warehouseCachedPayload = payload;
          _warehouseCachedPage = _warehousePage;
        }
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить данные: $error');
    }
  }

  Future<_SectionPayload> _loadPayload({
    required String token,
    required DirectorOrganization organization,
  }) async {
    switch (widget.section) {
      case DirectorSection.cash:
        final cashReport = await _getMap(
          token: token,
          path: '/api/director/cash-report',
          query: _baseQuery(),
        );
        final payments = await _getMap(
          token: token,
          path: '/api/director/payments',
          query: {..._baseQuery(), 'perPage': 20},
        );
        return _SectionPayload(primary: cashReport, secondary: payments);
      case DirectorSection.checks:
        final sales = await _getMap(
          token: token,
          path: '/api/director/sales',
          query: {
            ..._baseQuery(),
            if (_checksSearch.isNotEmpty) 'search': _checksSearch,
            'perPage': 20,
          },
        );
        final refunds = await _getMap(
          token: token,
          path: '/api/director/refunds',
          query: {..._baseQuery(), 'perPage': 20},
        );
        return _SectionPayload(primary: sales, secondary: refunds);
      case DirectorSection.warehouse:
        final warehouse = await _getMap(
          token: token,
          path: '/api/director/warehouse-statistics',
          query: {
            'organization_id': organization.id,
            if (_selectedStore != null) 'store_id': _selectedStore!.id,
            if (_warehouseSearch.isNotEmpty) 'search': _warehouseSearch,
            'page': 1,
            'perPage': _warehousePerPage,
          },
        );
        return _SectionPayload(primary: warehouse);
    }
  }

  Future<Map<String, dynamic>> _getMap({
    required String token,
    required String path,
    required Map<String, dynamic> query,
  }) async {
    try {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        path,
        queryParameters: query,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Future<Map<String, dynamic>> _postMap({
    required String token,
    required String path,
    required Map<String, dynamic> data,
  }) async {
    try {
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        ),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, dynamic> _baseQuery() {
    final organization = _selectedOrganization;
    return {
      if (organization != null) 'organization_id': organization.id,
      if (_selectedStore != null) 'store_id': _selectedStore!.id,
      if (widget.section == DirectorSection.cash && _selectedCashPosId != null)
        'pos_id': _selectedCashPosId,
      'from': _dateFormatter.format(_range.start),
      'to': _dateFormatter.format(_range.end),
    };
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }

    setState(() {
      _errorMessage = message;
      _isLoading = false;
    });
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

  List<DirectorPos> _availableCashPoses() {
    final stores = _selectedOrganization?.stores ?? const <DirectorStore>[];
    final selectedStoreId = _selectedStore?.id;
    return [
      for (final store in stores)
        if (selectedStoreId == null || store.id == selectedStoreId)
          for (final pos in store.poses) pos,
    ];
  }

  DirectorPos? _selectedCashPos() {
    final selectedId = _selectedCashPosId;
    if (selectedId == null) {
      return null;
    }
    for (final pos in _availableCashPoses()) {
      if (pos.id == selectedId) {
        return pos;
      }
    }
    return null;
  }

  Future<void> _selectCashPos() async {
    final poses = _availableCashPoses();
    final selected = await _showOptionSheet<DirectorPos?>(
      title: 'Выберите кассу',
      items: [
        const _OptionItem<DirectorPos?>('Все кассы', null),
        ...poses.map((pos) => _OptionItem<DirectorPos?>(pos.name, pos)),
      ],
    );
    if (!mounted) {
      return;
    }

    setState(() {
      _selectedCashPosId = selected?.id;
    });
    await _load(reloadFilters: false);
  }

  Future<void> _selectRange() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _range,
      locale: const Locale('ru', 'RU'),
      helpText: 'Выберите период',
      cancelText: 'Отмена',
      confirmText: 'Готово',
      saveText: 'Готово',
      fieldStartHintText: 'Начало',
      fieldEndHintText: 'Конец',
      fieldStartLabelText: 'Дата начала',
      fieldEndLabelText: 'Дата конца',
      builder: classicDatePickerThemeBuilder,
    );
    if (selected == null || !mounted) {
      return;
    }

    setState(() => _range = selected);
    await _load(reloadFilters: false);
  }

  Future<void> _openPaymentSheet(_PaymentKind kind) async {
    if (_payload == null || _selectedOrganization == null) {
      return;
    }

    setState(() => _preparingPaymentKind = kind);

    try {
      final token = await _requireToken();
      final poses = await _loadPosesForPayment(token);
      final expenseTypes =
          kind == _PaymentKind.expense
              ? await _loadExpenseTypesForPayment(token)
              : const <Map<String, dynamic>>[];

      if (!mounted) {
        return;
      }

      setState(() => _preparingPaymentKind = null);

      if (poses.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет доступных касс для платежа')),
        );
        return;
      }

      if (kind == _PaymentKind.expense && expenseTypes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось загрузить типы расходов')),
        );
        return;
      }

      final created = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        showDragHandle: true,
        builder: (context) {
          return _CashPaymentFormSheet(
            kind: kind,
            organizationId: _selectedOrganization!.id,
            selectedStore: _selectedStore,
            stores: _selectedOrganization!.stores,
            poses: poses,
            expenseTypes: expenseTypes,
            onSubmit: _submitPayment,
          );
        },
      );

      if (created == true && mounted) {
        await _load(reloadFilters: false);
      }
    } on AppException catch (exception) {
      if (mounted) {
        setState(() => _preparingPaymentKind = null);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (mounted) {
        setState(() => _preparingPaymentKind = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось подготовить платеж: $error')),
        );
      }
    }
  }

  Future<List<Map<String, dynamic>>> _loadPosesForPayment(String token) async {
    final payload = _payload;
    if (payload != null) {
      final existingPoses = _nestedList(payload.primary, 'poses');
      if (existingPoses.isNotEmpty) {
        return existingPoses;
      }
    }

    final cashReport = await _getMap(
      token: token,
      path: '/api/director/cash-report',
      query: _baseQuery(),
    );
    return _nestedList(cashReport, 'poses');
  }

  Future<List<Map<String, dynamic>>> _loadExpenseTypesForPayment(
    String token,
  ) async {
    final response = await _getMap(
      token: token,
      path: '/api/director/expense-types',
      query: _baseQuery(),
    );
    return _dataList(response);
  }

  Future<bool> _submitPayment(_PaymentDraft draft) async {
    if (_isSubmittingPayment) {
      return false;
    }

    setState(() => _isSubmittingPayment = true);
    try {
      final token = await _requireToken();
      await _postMap(
        token: token,
        path: '/api/director/payments',
        data: {
          'organization_id': draft.organizationId,
          'store_id': draft.storeId,
          'pos_id': draft.posId,
          'account_id': draft.accountId,
          'is_expense': draft.kind == _PaymentKind.expense,
          'amount': draft.amount,
          'date': _paymentDateFormatter.format(draft.date),
          if (draft.expenseTypeId != null)
            'expense_type_id': draft.expenseTypeId,
          if (draft.comment.trim().isNotEmpty) 'comment': draft.comment.trim(),
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              draft.kind == _PaymentKind.expense
                  ? 'Расход создан'
                  : 'Взнос создан',
            ),
          ),
        );
      }
      return true;
    } on AppException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
      return false;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать платеж: $error')),
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isSubmittingPayment = false);
      }
    }
  }

  Future<void> _submitChecksSearch() async {
    final nextSearch = _checksSearchController.text.trim();
    if (nextSearch == _checksSearch && _payload != null) {
      return;
    }
    if (nextSearch.isEmpty) {
      await _restoreChecksCachedList();
      return;
    }

    if (_checksSearch.isEmpty && _payload != null) {
      _checksCachedPayload = _payload;
    }
    setState(() {
      _checksSearch = nextSearch;
      _saleDetails = const {};
      _saleDetailErrors = const {};
      _loadingSaleId = null;
      _expandedSaleId = null;
    });
    await _load(reloadFilters: false);
  }

  Future<void> _clearChecksSearch() async {
    if (_checksSearchController.text.isEmpty && _checksSearch.isEmpty) {
      return;
    }

    _checksSearchController.clear();
    await _restoreChecksCachedList();
  }

  Future<void> _restoreChecksCachedList() async {
    final cachedPayload = _checksCachedPayload;
    if (cachedPayload != null) {
      setState(() {
        _checksSearch = '';
        _payload = cachedPayload;
        _isLoading = false;
        _errorMessage = null;
        _saleDetails = const {};
        _saleDetailErrors = const {};
        _loadingSaleId = null;
        _expandedSaleId = null;
      });
      return;
    }

    setState(() => _checksSearch = '');
    await _load(reloadFilters: false);
  }

  void _resetChecksSearchCache() {
    _checksSearchController.clear();
    _checksSearch = '';
    _checksCachedPayload = null;
    _saleDetails = const {};
    _saleDetailErrors = const {};
    _loadingSaleId = null;
    _expandedSaleId = null;
  }

  Future<void> _submitWarehouseSearch() async {
    final nextSearch = _warehouseSearchController.text.trim();
    if (nextSearch == _warehouseSearch && _payload != null) {
      return;
    }
    if (nextSearch.isEmpty) {
      await _restoreWarehouseCachedList();
      return;
    }

    if (_warehouseSearch.isEmpty && _payload != null) {
      _warehouseCachedPayload = _payload;
      _warehouseCachedPage = _warehousePage;
    }
    setState(() => _warehouseSearch = nextSearch);
    await _load(reloadFilters: false);
  }

  Future<void> _scanWarehouseBarcode() async {
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const BarcodeScannerPage()),
    );
    if (barcode == null || !mounted) {
      return;
    }

    _warehouseSearchController.text = barcode;
    FocusManager.instance.primaryFocus?.unfocus();
    await _submitWarehouseSearch();
  }

  Future<void> _clearWarehouseSearch() async {
    if (_warehouseSearchController.text.isEmpty && _warehouseSearch.isEmpty) {
      return;
    }

    _warehouseSearchController.clear();
    await _restoreWarehouseCachedList();
  }

  Future<void> _restoreWarehouseCachedList() async {
    final cachedPayload = _warehouseCachedPayload;
    if (cachedPayload != null) {
      setState(() {
        _warehouseSearch = '';
        _warehousePage = _warehouseCachedPage;
        _payload = cachedPayload;
        _isLoading = false;
        _isLoadingWarehouseMore = false;
        _errorMessage = null;
      });
      return;
    }

    setState(() => _warehouseSearch = '');
    await _load(reloadFilters: false);
  }

  void _resetWarehouseSearchCache() {
    _warehouseSearchController.clear();
    _warehouseSearch = '';
    _warehousePage = 1;
    _warehouseCachedPage = 1;
    _warehouseCachedPayload = null;
    _isLoadingWarehouseMore = false;
  }

  Future<void> _loadMoreWarehouse() async {
    final payload = _payload;
    final organization = _selectedOrganization;
    if (_isLoadingWarehouseMore ||
        payload == null ||
        organization == null ||
        !_hasNextPage(payload.primary)) {
      return;
    }

    setState(() => _isLoadingWarehouseMore = true);
    try {
      final token = await _requireToken();
      final nextPage = _warehousePage + 1;
      final response = await _getMap(
        token: token,
        path: '/api/director/warehouse-statistics',
        query: {
          'organization_id': organization.id,
          if (_selectedStore != null) 'store_id': _selectedStore!.id,
          if (_warehouseSearch.isNotEmpty) 'search': _warehouseSearch,
          'page': nextPage,
          'perPage': _warehousePerPage,
        },
      );
      if (!mounted) {
        return;
      }

      setState(() {
        _warehousePage = nextPage;
        final mergedPayload = _SectionPayload(
          primary: _mergePaginatedResponse(payload.primary, response),
          secondary: payload.secondary,
        );
        _payload = mergedPayload;
        if (_warehouseSearch.isEmpty) {
          _warehouseCachedPayload = mergedPayload;
          _warehouseCachedPage = nextPage;
        }
        _isLoadingWarehouseMore = false;
      });
    } on AppException catch (exception) {
      if (mounted) {
        setState(() => _isLoadingWarehouseMore = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (mounted) {
        setState(() => _isLoadingWarehouseMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось загрузить товары: $error')),
        );
      }
    }
  }

  Future<void> _openInventoryPage() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final organization = _selectedOrganization;
    if (organization == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите организацию')));
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => InventoryPage(
              organization: organization,
              selectedStore: _selectedStore,
            ),
      ),
    );
  }

  Future<void> _openSupplyPage() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final organization = _selectedOrganization;
    if (organization == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите организацию')));
      return;
    }

    final mode = await chooseSupplyEntryMode(context);
    if (!mounted || mode == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => SupplyPage(
              organization: organization,
              selectedStore: _selectedStore,
              initialMode: mode,
            ),
      ),
    );
  }

  Future<void> _openProductsPage() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final organization = _selectedOrganization;
    if (organization == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductsPage(organizationId: organization.id),
      ),
    );
    if (mounted) await _load(reloadFilters: false);
  }

  Future<void> _openProductEditor(Map<String, dynamic> warehouseItem) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final organization = _selectedOrganization;
    final productId = _entityId(warehouseItem, const ['product_id', 'id']);
    if (organization == null || productId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось определить товар')),
      );
      return;
    }

    Map<String, dynamic> product = warehouseItem;
    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/products/$productId',
        query: {'organization_id': organization.id},
      );
      final data = response['data'];
      if (data is Map) product = Map<String, dynamic>.from(data);
    } on Object {
      // Warehouse statistics often already contains the complete product.
      // The editor will validate any field absent from this fallback payload.
    }
    if (!mounted) return;

    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(
        builder:
            (_) => ProductFormPage(
              organizationId: organization.id,
              product: product,
            ),
      ),
    );
    if (updated != null && mounted) {
      await _load(reloadFilters: false);
    }
  }

  Future<void> _loadSaleDetail(Map<String, dynamic> sale) async {
    final saleId = _saleId(sale);
    if (saleId == null ||
        _saleDetails.containsKey(saleId) ||
        _loadingSaleId == saleId) {
      return;
    }

    setState(() {
      _loadingSaleId = saleId;
      _saleDetailErrors = {..._saleDetailErrors}..remove(saleId);
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/sales/$saleId',
        query: const {},
      );
      final data = response['data'];
      if (!mounted) {
        return;
      }

      if (data is Map) {
        setState(() {
          _saleDetails = {
            ..._saleDetails,
            saleId: Map<String, dynamic>.from(data),
          };
          _loadingSaleId = null;
        });
      } else {
        setState(() {
          _saleDetailErrors = {
            ..._saleDetailErrors,
            saleId: 'Не удалось прочитать детали чека',
          };
          _loadingSaleId = null;
        });
      }
    } on AppException catch (exception) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saleDetailErrors = {..._saleDetailErrors, saleId: exception.message};
        _loadingSaleId = null;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saleDetailErrors = {
          ..._saleDetailErrors,
          saleId: 'Не удалось загрузить детали: $error',
        };
        _loadingSaleId = null;
      });
    }
  }

  void _toggleSaleDetail(Map<String, dynamic> sale) {
    final saleId = _saleId(sale);
    if (saleId == null) {
      return;
    }

    setState(() {
      _expandedSaleId = _expandedSaleId == saleId ? null : saleId;
    });

    if (_expandedSaleId == saleId) {
      _loadSaleDetail(sale);
    }
  }

  Future<T?> _showOptionSheet<T>({
    required String title,
    required List<_OptionItem<T>> items,
  }) async {
    final selected = await showModalBottomSheet<_OptionItem<T>>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return ListTile(
                        title: Text(item.label),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).pop(item),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    return selected?.value;
  }

  @override
  Widget build(BuildContext context) {
    final isChecksSection = widget.section == DirectorSection.checks;
    final isWarehouseSection = widget.section == DirectorSection.warehouse;
    final isCashSection = widget.section == DirectorSection.cash;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (isWarehouseSection || isChecksSection) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => _load(reloadFilters: false),
            child: ListView(
              controller: _sectionScrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                isChecksSection ? 6 : 16,
                12,
                isChecksSection ? 0 : 16,
                24,
              ),
              children: [
                if (isCashSection) ...[
                  _CashFiltersPanel(
                    cashPosName: _selectedCashPos()?.name ?? 'Все кассы',
                    rangeText: _formatRange(_range),
                    onCashPosTap: _selectCashPos,
                    onRangeTap: _selectRange,
                  ),
                  const SizedBox(height: 16),
                ] else if (isChecksSection) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: BlueFilterButton(
                      label: _formatRange(_range),
                      onTap: _selectRange,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: _WarehouseSearchField(
                      controller: _checksSearchController,
                      hintText: 'Поиск чека',
                      onSubmitted: _submitChecksSearch,
                      onClear: _clearChecksSearch,
                    ),
                  ),
                  const SizedBox(height: 20),
                ] else ...[
                  _WarehouseSearchField(
                    controller: _warehouseSearchController,
                    hintText: 'Поиск товара',
                    onScan: _scanWarehouseBarcode,
                    onSubmitted: _submitWarehouseSearch,
                    onClear: _clearWarehouseSearch,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_isLoading) ...[
                  const SizedBox(height: 72),
                  const Center(
                    child: CircularProgressIndicator(color: Color(0xFF173729)),
                  ),
                ] else if (_errorMessage != null) ...[
                  _ErrorCard(
                    message: _errorMessage!,
                    onRetry: () => _load(reloadFilters: false),
                  ),
                ] else if (_payload != null) ...[
                  ..._buildSectionContent(context, widget.section, _payload!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSectionContent(
    BuildContext context,
    DirectorSection section,
    _SectionPayload payload,
  ) {
    switch (section) {
      case DirectorSection.cash:
        return [
          _CashActionBar(
            onExpenseTap: () => _openPaymentSheet(_PaymentKind.expense),
            onIncomeTap: () => _openPaymentSheet(_PaymentKind.income),
            preparingKind: _preparingPaymentKind,
          ),
          const SizedBox(height: 16),
          _CashSummaryTable(
            values: {
              'Начало': _summaryValue(payload.primary, 'opening_cash_total'),
              'Продажи': _summaryValue(payload.primary, 'sales_total'),
              'Возвраты': _summaryValue(payload.primary, 'refunds_total'),
              'Взносы': _summaryValue(payload.primary, 'income_total'),
              'Расходы': _summaryValue(payload.primary, 'expense_total'),
              'Ожидаемый баланс': _summaryValue(
                payload.primary,
                'expected_cash_balance',
              ),
              'Конец': _summaryValue(payload.primary, 'closing_cash_total'),
              'Разница': _summaryValue(payload.primary, 'difference'),
            },
          ),
          const SizedBox(height: 16),
          _CashPaymentsList(
            items: _dataList(payload.secondary),
            isVisible: _showPayments,
            onTap: () => setState(() => _showPayments = !_showPayments),
          ),
          const SizedBox(height: 16),
          _CashPosList(items: _nestedList(payload.primary, 'poses')),
        ];
      case DirectorSection.checks:
        return [
          _ChecksReceiptList(
            sales: _dataList(payload.primary),
            saleDetails: _saleDetails,
            loadingSaleId: _loadingSaleId,
            expandedSaleId: _expandedSaleId,
            saleDetailErrors: _saleDetailErrors,
            onToggleSale: _toggleSaleDetail,
          ),
        ];
      case DirectorSection.warehouse:
        return [
          _WarehouseActionEntry(
            title: 'Инвентаризация',
            icon: Icons.inventory_2_outlined,
            onTap: _openInventoryPage,
          ),
          const SizedBox(height: 10),
          _WarehouseActionEntry(
            title: 'Приемка',
            icon: Icons.move_to_inbox_outlined,
            onTap: _openSupplyPage,
          ),
          const SizedBox(height: 10),
          _WarehouseActionEntry(
            title: 'Товары',
            icon: Icons.shopping_bag_outlined,
            onTap: _openProductsPage,
          ),
          const SizedBox(height: 18),
          _WarehouseStockTable(
            items: _dataList(payload.primary),
            onItemTap: _openProductEditor,
          ),
          if (_dataList(payload.primary).isNotEmpty &&
              _hasNextPage(payload.primary)) ...[
            const SizedBox(height: 14),
            Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child:
                    _isLoadingWarehouseMore
                        ? const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF1E88E5),
                        )
                        : null,
              ),
            ),
          ],
        ];
    }
  }

  List<Map<String, dynamic>> _nestedList(
    Map<String, dynamic> response,
    String key,
  ) {
    final data = response['data'];
    final raw = data is Map<String, dynamic> ? data[key] : response[key];
    if (raw is! List) {
      return const [];
    }

    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  List<Map<String, dynamic>> _dataList(Map<String, dynamic> response) {
    final raw = response['data'];
    if (raw is! List) {
      return const [];
    }

    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<String, dynamic> _mergePaginatedResponse(
    Map<String, dynamic> current,
    Map<String, dynamic> next,
  ) {
    return {
      ...next,
      'data': [..._dataList(current), ..._dataList(next)],
    };
  }

  bool _hasNextPage(Map<String, dynamic> response) {
    final links = response['links'];
    if (links is Map && links['next'] != null) {
      return true;
    }

    final meta = response['meta'];
    if (meta is Map) {
      final currentPage = _asNum(meta['current_page'])?.toInt();
      final lastPage = _asNum(meta['last_page'])?.toInt();
      if (currentPage != null && lastPage != null) {
        return currentPage < lastPage;
      }
      final total = _asNum(meta['total'])?.toInt();
      final perPage = _asNum(meta['per_page'])?.toInt() ?? _warehousePerPage;
      if (total != null) {
        return _dataList(response).length < total && perPage > 0;
      }
    }

    return _dataList(response).length >= _warehousePage * _warehousePerPage;
  }

  String _summaryValue(Map<String, dynamic> response, String key) {
    final data = response['data'];
    final summary =
        data is Map<String, dynamic> ? data['summary'] : response['summary'];
    if (summary is! Map) {
      return '0';
    }

    return _formatValue(summary[key]);
  }

  String _formatRange(DateTimeRange range) {
    final formatter = DateFormat('d MMMM', 'ru_RU');
    return '${formatter.format(range.start)} — ${formatter.format(range.end)}';
  }
}

class _WarehouseActionEntry extends StatelessWidget {
  const _WarehouseActionEntry({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
      height: 1.1,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF1E88E5), width: 1.2),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF1E88E5), size: 24),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: titleStyle)),
            const Icon(
              Icons.arrow_forward_rounded,
              color: Color(0xFF1E88E5),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionPayload {
  const _SectionPayload({required this.primary, this.secondary = const {}});

  final Map<String, dynamic> primary;
  final Map<String, dynamic> secondary;
}

enum _PaymentKind { expense, income }

class _PaymentDraft {
  const _PaymentDraft({
    required this.kind,
    required this.organizationId,
    required this.storeId,
    required this.posId,
    required this.accountId,
    required this.amount,
    required this.date,
    required this.comment,
    this.expenseTypeId,
  });

  final _PaymentKind kind;
  final String organizationId;
  final String storeId;
  final String posId;
  final String accountId;
  final double amount;
  final DateTime date;
  final String comment;
  final String? expenseTypeId;
}

class _CashFiltersPanel extends StatelessWidget {
  const _CashFiltersPanel({
    required this.cashPosName,
    required this.rangeText,
    required this.onCashPosTap,
    required this.onRangeTap,
  });

  final String cashPosName;
  final String rangeText;
  final VoidCallback onCashPosTap;
  final VoidCallback onRangeTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        BlueFilterButton(
          label: cashPosName,
          icon: Icons.point_of_sale_rounded,
          onTap: onCashPosTap,
        ),
        const SizedBox(height: 10),
        BlueFilterButton(label: rangeText, onTap: onRangeTap),
      ],
    );
  }
}

class _CashActionBar extends StatelessWidget {
  const _CashActionBar({
    required this.onExpenseTap,
    required this.onIncomeTap,
    required this.preparingKind,
  });

  final VoidCallback onExpenseTap;
  final VoidCallback onIncomeTap;
  final _PaymentKind? preparingKind;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _CashActionButton(
            label: 'Расход',
            icon: Icons.remove_rounded,
            color: const Color(0xFFE53935),
            onTap: onExpenseTap,
            isLoading: preparingKind == _PaymentKind.expense,
            isDisabled: preparingKind != null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _CashActionButton(
            label: 'Взнос',
            icon: Icons.add_rounded,
            color: const Color(0xFF1E8E3E),
            onTap: onIncomeTap,
            isLoading: preparingKind == _PaymentKind.income,
            isDisabled: preparingKind != null,
          ),
        ),
      ],
    );
  }
}

class _CashActionButton extends StatelessWidget {
  const _CashActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    required this.isLoading,
    required this.isDisabled,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool isLoading;
  final bool isDisabled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: FilledButton.icon(
        onPressed: isDisabled ? null : onTap,
        icon:
            isLoading
                ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                : Icon(icon, size: 24),
        label: Text(
          label,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
    );
  }
}

class _CashSummaryTable extends StatelessWidget {
  const _CashSummaryTable({required this.values});

  final Map<String, String> values;

  @override
  Widget build(BuildContext context) {
    final headerStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
      height: 1.1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Кассовый отчет', style: headerStyle),
        const SizedBox(height: 10),
        const Divider(height: 1, color: Color(0xFFE5E5E5)),
        for (final entry in values.entries)
          Container(
            height: 48,
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE5E5E5))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    entry.key,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF202124),
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                _FittedEndText(
                  text: entry.value,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CashPaymentsList extends StatelessWidget {
  const _CashPaymentsList({
    required this.items,
    required this.isVisible,
    required this.onTap,
  });

  final List<Map<String, dynamic>> items;
  final bool isVisible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
      height: 1.1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 42,
            child: Row(
              children: [
                Expanded(child: Text('Платежи', style: titleStyle)),
                AnimatedRotation(
                  turns: isVisible ? 0.5 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Color(0xFF202124),
                    size: 30,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!isVisible)
          const SizedBox(height: 10)
        else if (items.isEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Center(
              child: Text(
                'Нет платежей',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF66766D),
                ),
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 10),
          DecoratedBox(
            decoration: const BoxDecoration(color: Color(0xFFFAFAFA)),
            child: Column(
              children: [for (final item in items) _CashPaymentRow(item: item)],
            ),
          ),
        ],
      ],
    );
  }
}

class _CashPaymentRow extends StatelessWidget {
  const _CashPaymentRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final isExpense = item['is_expense'] == true;
    final amount = _formatMoney(_firstExistingValue(item, const ['amount']));
    final date = _formatReceiptDate(
      _firstExistingValue(item, const ['date', 'created_at']),
    );
    final comment = _formatPlain(
      _firstExistingValue(item, const [
        'comment',
        'expense_type_name',
        'number',
      ]),
    );
    final color = isExpense ? const Color(0xFFE53935) : const Color(0xFF1E8E3E);
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w400,
      height: 1.1,
    );

    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE5E5E5))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Icon(
              isExpense
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              color: color,
              size: 22,
            ),
          ),
          Expanded(
            child: Text(
              comment == '0' ? (isExpense ? 'Расход' : 'Взнос') : comment,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isExpense ? '-' : '+'}$amount',
                style: style?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                date,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: const Color(0xFF66766D)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CashPosList extends StatelessWidget {
  const _CashPosList({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
      height: 1.1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Кассы', style: titleStyle),
        const SizedBox(height: 10),
        const Divider(height: 1, color: Color(0xFFE5E5E5)),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Center(
              child: Text(
                'Нет касс',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: const Color(0xFF66766D),
                ),
              ),
            ),
          )
        else
          for (final item in items) _CashPosRow(item: item),
      ],
    );
  }
}

class _CashPosRow extends StatelessWidget {
  const _CashPosRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w400,
      height: 1.06,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE5E5E5))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _displayName(item, const ['name', 'pos_name', 'title']),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          _FittedEndText(
            text: _formatMoney(
              _firstExistingValue(item, const [
                'balance',
                'closing_cash',
                'cash_balance',
              ]),
            ),
            style: style?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _CashPaymentFormSheet extends StatefulWidget {
  const _CashPaymentFormSheet({
    required this.kind,
    required this.organizationId,
    required this.selectedStore,
    required this.stores,
    required this.poses,
    required this.expenseTypes,
    required this.onSubmit,
  });

  final _PaymentKind kind;
  final String organizationId;
  final DirectorStore? selectedStore;
  final List<DirectorStore> stores;
  final List<Map<String, dynamic>> poses;
  final List<Map<String, dynamic>> expenseTypes;
  final Future<bool> Function(_PaymentDraft draft) onSubmit;

  @override
  State<_CashPaymentFormSheet> createState() => _CashPaymentFormSheetState();
}

class _CashPaymentFormSheetState extends State<_CashPaymentFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _commentController = TextEditingController();
  late DirectorStore? _store;
  Map<String, dynamic>? _pos;
  Map<String, dynamic>? _expenseType;
  DateTime _date = DateTime.now();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _store = widget.selectedStore ?? _storeForPos(widget.poses.first);
    _pos = _firstOrNull(_posesForStore(_store)) ?? widget.poses.first;
    _expenseType =
        widget.expenseTypes.isEmpty ? null : widget.expenseTypes.first;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title =
        widget.kind == _PaymentKind.expense ? 'Новый расход' : 'Новый взнос';
    final poses = _posesForStore(_store);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF202124),
                ),
              ),
              const SizedBox(height: 16),
              if (widget.selectedStore == null)
                _SheetDropdown<DirectorStore>(
                  label: 'Магазин',
                  value: _store,
                  items: widget.stores,
                  itemLabel: (store) => store.name,
                  onChanged: (store) {
                    setState(() {
                      _store = store;
                      final storePoses = _posesForStore(store);
                      _pos = _firstOrNull(storePoses);
                    });
                  },
                ),
              if (widget.selectedStore == null) const SizedBox(height: 12),
              _SheetDropdown<Map<String, dynamic>>(
                label: 'Касса',
                value: poses.contains(_pos) ? _pos : _firstOrNull(poses),
                items: poses,
                itemLabel:
                    (pos) => _displayName(pos, const ['name', 'pos_name']),
                onChanged: (pos) => setState(() => _pos = pos),
              ),
              const SizedBox(height: 12),
              if (widget.kind == _PaymentKind.expense) ...[
                _SheetDropdown<Map<String, dynamic>>(
                  label: 'Тип расхода',
                  value:
                      widget.expenseTypes.contains(_expenseType)
                          ? _expenseType
                          : _firstOrNull(widget.expenseTypes),
                  items: widget.expenseTypes,
                  itemLabel:
                      (type) => _displayName(type, const ['name', 'title']),
                  onChanged: (type) => setState(() => _expenseType = type),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _inputDecoration('Сумма'),
                validator: (value) {
                  final parsed = double.tryParse(
                    (value ?? '').trim().replaceAll(',', '.'),
                  );
                  if (parsed == null || parsed <= 0) {
                    return 'Введите сумму';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _commentController,
                minLines: 2,
                maxLines: 3,
                decoration: _inputDecoration('Комментарий'),
              ),
              const SizedBox(height: 12),
              BlueFilterButton(
                label: DateFormat('dd.MM.yyyy HH:mm').format(_date),
                icon: Icons.event_rounded,
                onTap: _pickDate,
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  onPressed: _isSubmitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        widget.kind == _PaymentKind.expense
                            ? const Color(0xFFE53935)
                            : const Color(0xFF1E8E3E),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  child:
                      _isSubmitting
                          ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : Text(
                            widget.kind == _PaymentKind.expense
                                ? 'Создать расход'
                                : 'Создать взнос',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Color(0xFF1E88E5), width: 1.4),
      ),
    );
  }

  List<Map<String, dynamic>> _posesForStore(DirectorStore? store) {
    if (store == null) {
      return widget.poses;
    }
    final filtered =
        widget.poses
            .where((pos) => _stringId(pos['store_id']) == store.id)
            .toList();
    return filtered.isEmpty ? widget.poses : filtered;
  }

  DirectorStore? _storeForPos(Map<String, dynamic> pos) {
    final storeId = _stringId(pos['store_id']);
    if (storeId == null) {
      return _firstOrNull(widget.stores);
    }
    for (final store in widget.stores) {
      if (store.id == storeId) {
        return store;
      }
    }
    return _firstOrNull(widget.stores);
  }

  Future<void> _pickDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 3)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: _date,
      locale: const Locale('ru', 'RU'),
      builder: classicDatePickerThemeBuilder,
    );
    if (selectedDate == null || !mounted) {
      return;
    }

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (selectedTime == null || !mounted) {
      return;
    }

    setState(() {
      _date = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        selectedTime.hour,
        selectedTime.minute,
      );
    });
  }

  Future<void> _submit() async {
    final pos = _pos;
    final store = _store ?? (pos == null ? null : _storeForPos(pos));
    final accountId = pos == null ? null : _accountId(pos);
    final posId = pos == null ? null : _entityId(pos, const ['id', 'pos_id']);
    final expenseTypeId =
        _expenseType == null
            ? null
            : _entityId(_expenseType!, const ['id', 'expense_type_id']);

    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (store == null || posId == null || accountId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите кассу со счетом')));
      return;
    }
    if (widget.kind == _PaymentKind.expense && expenseTypeId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите тип расхода')));
      return;
    }

    setState(() => _isSubmitting = true);
    final amount = double.parse(
      _amountController.text.trim().replaceAll(',', '.'),
    );
    final created = await widget.onSubmit(
      _PaymentDraft(
        kind: widget.kind,
        organizationId: widget.organizationId,
        storeId: store.id,
        posId: posId,
        accountId: accountId,
        expenseTypeId: expenseTypeId,
        amount: amount,
        date: _date,
        comment: _commentController.text,
      ),
    );
    if (!mounted) {
      return;
    }
    setState(() => _isSubmitting = false);
    if (created) {
      Navigator.of(context).pop(true);
    }
  }
}

class _SheetDropdown<T> extends StatelessWidget {
  const _SheetDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<T> items;
  final String Function(T item) itemLabel;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      items:
          items
              .map(
                (item) => DropdownMenuItem<T>(
                  value: item,
                  child: Text(
                    itemLabel(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
      onChanged: items.isEmpty ? null : onChanged,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: Color(0xFF1E88E5), width: 1.4),
        ),
      ),
    );
  }
}

class _WarehouseSearchField extends StatelessWidget {
  const _WarehouseSearchField({
    required this.controller,
    required this.hintText,
    required this.onSubmitted,
    required this.onClear,
    this.onScan,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onSubmitted;
  final VoidCallback onClear;
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          return TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => onSubmitted(),
            decoration: InputDecoration(
              hintText: hintText,
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFF1E88E5),
                size: 21,
              ),
              suffixIcon:
                  value.text.isEmpty && onScan == null
                      ? null
                      : SizedBox(
                        width: onScan == null ? 92 : 138,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (value.text.isNotEmpty)
                              IconButton(
                                onPressed: onClear,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Color(0xFF1E88E5),
                                  size: 20,
                                ),
                              ),
                            if (value.text.isNotEmpty)
                              IconButton(
                                onPressed: onSubmitted,
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Color(0xFF1E88E5),
                                  size: 21,
                                ),
                              ),
                            if (onScan != null)
                              IconButton(
                                tooltip: 'Сканировать штрихкод',
                                onPressed: onScan,
                                icon: SvgPicture.asset(
                                  'assets/icons/scanner.svg',
                                  width: 21,
                                  height: 21,
                                  colorFilter: const ColorFilter.mode(
                                    Color(0xFF1E88E5),
                                    BlendMode.srcIn,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
              filled: false,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(
                  color: Color(0xFF1E88E5),
                  width: 1.2,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(
                  color: Color(0xFF1E88E5),
                  width: 1.4,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WarehouseStockTable extends StatelessWidget {
  const _WarehouseStockTable({required this.items, required this.onItemTap});

  final List<Map<String, dynamic>> items;
  final ValueChanged<Map<String, dynamic>> onItemTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Center(
          child: Text(
            'Нет остатков',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: const Color(0xFF66766D),
            ),
          ),
        ),
      );
    }

    final headerStyle = theme.textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
      height: 1.1,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(flex: 42, child: Text('Название', style: headerStyle)),
              Expanded(
                flex: 12,
                child: Text(
                  'Ост.',
                  textAlign: TextAlign.right,
                  style: headerStyle,
                ),
              ),
              Expanded(
                flex: 25,
                child: Text(
                  'Себ.',
                  textAlign: TextAlign.right,
                  style: headerStyle,
                ),
              ),
              Expanded(
                flex: 25,
                child: Text(
                  'Сумма',
                  textAlign: TextAlign.right,
                  style: headerStyle,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE5E5E5)),
        for (final item in items)
          _WarehouseStockRow(item: item, onTap: () => onItemTap(item)),
      ],
    );
  }
}

class _WarehouseStockRow extends StatelessWidget {
  const _WarehouseStockRow({required this.item, required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w400,
      height: 1.06,
    );

    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFE5E5E5))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: 42,
              child: Text(
                _formatPlain(
                  _firstExistingValue(item, const [
                    'name',
                    'product_name',
                    'item_name',
                    'title',
                  ]),
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            Expanded(
              flex: 8,
              child: _FittedEndText(
                text: _formatWarehouseQuantity(item),
                style: style,
              ),
            ),
            Expanded(
              flex: 25,
              child: _FittedEndText(
                text: _formatMoney(
                  _firstExistingValue(item, const [
                    'arrival_price',
                    'arrival_cost',
                    'cost_price',
                    'purchase_price',
                    'arrival_total',
                  ]),
                ),
                style: style,
              ),
            ),
            Expanded(
              flex: 25,
              child: _FittedEndText(
                text: _formatMoney(
                  _firstExistingValue(item, const [
                    'selling_total',
                    'total_amount',
                    'amount',
                    'sum',
                  ]),
                ),
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FittedEndText extends StatelessWidget {
  const _FittedEndText({required this.text, required this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.right,
          style: style,
        ),
      ),
    );
  }
}

class _ChecksReceiptList extends StatelessWidget {
  const _ChecksReceiptList({
    required this.sales,
    required this.saleDetails,
    required this.loadingSaleId,
    required this.expandedSaleId,
    required this.saleDetailErrors,
    required this.onToggleSale,
  });

  final List<Map<String, dynamic>> sales;
  final Map<String, Map<String, dynamic>> saleDetails;
  final String? loadingSaleId;
  final String? expandedSaleId;
  final Map<String, String> saleDetailErrors;
  final ValueChanged<Map<String, dynamic>> onToggleSale;

  @override
  Widget build(BuildContext context) {
    if (sales.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(right: 16, top: 32),
        child: Center(
          child: Text(
            'Нет продаж',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF66766D)),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xFFFAFAFA)),
      child: Column(
        children: [
          for (var index = 0; index < sales.length; index++)
            _ReceiptTile(
              sale: sales[index],
              detail: saleDetails[_saleId(sales[index])],
              isLoading: loadingSaleId == _saleId(sales[index]),
              isExpanded: expandedSaleId == _saleId(sales[index]),
              errorMessage: saleDetailErrors[_saleId(sales[index])],
              onTap: () => onToggleSale(sales[index]),
            ),
        ],
      ),
    );
  }
}

class _ReceiptTile extends StatelessWidget {
  const _ReceiptTile({
    required this.sale,
    required this.detail,
    required this.isLoading,
    required this.isExpanded,
    required this.errorMessage,
    required this.onTap,
  });

  final Map<String, dynamic> sale;
  final Map<String, dynamic>? detail;
  final bool isLoading;
  final bool isExpanded;
  final String? errorMessage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.only(left: 6, right: 16),
              child: _ReceiptHeader(sale: sale),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: _ReceiptDetails(
              sale: detail ?? sale,
              isLoading: isLoading,
              errorMessage: errorMessage,
            ),
            crossFadeState:
                isExpanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
            sizeCurve: Curves.easeInOut,
          ),
        ],
      ),
    );
  }
}

class _ReceiptHeader extends StatelessWidget {
  const _ReceiptHeader({required this.sale});

  final Map<String, dynamic> sale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final number = _receiptNumber(sale);
    final total = _formatMoney(
      _firstExistingValue(sale, const [
        'total_amount',
        'net_amount',
        'amount',
        'sum',
        'total',
      ]),
    );
    final date = _formatReceiptDate(
      _firstExistingValue(sale, const ['created_at', 'date', 'sold_at']),
    );
    final cashier = _cashierName(sale);

    final baseStyle = theme.textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w400,
      height: 1.1,
    );

    return SizedBox(
      height: 42,
      child: Row(
        children: [
          Expanded(
            flex: 32,
            child: Text(
              number,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: baseStyle,
            ),
          ),
          Expanded(
            flex: 28,
            child: _FittedEndText(
              text: total,
              style: baseStyle?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          SizedBox(width: 4),
          Expanded(
            flex: 28,
            child: Text(
              date,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: baseStyle,
            ),
          ),
          Expanded(
            flex: 22,
            child: Text(
              cashier,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: baseStyle,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptDetails extends StatelessWidget {
  const _ReceiptDetails({
    required this.sale,
    required this.isLoading,
    required this.errorMessage,
  });

  final Map<String, dynamic> sale;
  final bool isLoading;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final items = _receiptItems(sale);
    final payments = _receiptPayments(sale);
    final refunds = _receiptRefunds(sale);

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFFF7F7F7),
        border: Border(top: BorderSide(color: Color(0xFFE5E5E5))),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 18, 16, 12),
        child:
            isLoading
                ? const SizedBox(
                  height: 92,
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF1E88E5)),
                  ),
                )
                : errorMessage != null
                ? Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    errorMessage!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFFE53935),
                    ),
                  ),
                )
                : Column(
                  children: [
                    const _ReceiptItemsHeader(),
                    const SizedBox(height: 10),
                    if (items.isEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Нет товаров',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: const Color(0xFF66766D)),
                        ),
                      )
                    else
                      for (final item in items) _ReceiptProductRow(item: item),
                    const SizedBox(height: 10),
                    const Divider(height: 1, color: Color(0xFFE1E1E1)),
                    _ReceiptSummaryRow(
                      label: 'Сумма',
                      value: _formatMoney(
                        _firstExistingValue(sale, const [
                          'total_amount',
                          'net_amount',
                          'amount',
                          'sum',
                          'total',
                        ]),
                      ),
                    ),
                    _ReceiptSummaryRow(
                      label: 'Оплачено',
                      value: _formatMoney(_sumAmount(payments)),
                    ),
                    _ReceiptSummaryRow(
                      label: 'Возвраты',
                      value: _formatMoney(_sumAmount(refunds)),
                    ),
                    _ReceiptSummaryRow(
                      label: 'Прибыль',
                      value: _formatMoney(
                        _firstExistingValue(sale, const [
                          'profit',
                          'gross_profit',
                          'margin_amount',
                          'income',
                        ]),
                      ),
                    ),
                    if (refunds.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _ReceiptSubsection(
                        title: 'Возвраты',
                        items: refunds,
                        valueKeys: const ['total_amount', 'amount', 'sum'],
                      ),
                    ],
                  ],
                ),
      ),
    );
  }
}

class _ReceiptItemsHeader extends StatelessWidget {
  const _ReceiptItemsHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
      height: 1.1,
    );

    return Row(
      children: [
        Expanded(flex: 38, child: Text('Товар', style: style)),
        Expanded(
          flex: 22,
          child: Text('Цена', textAlign: TextAlign.right, style: style),
        ),
        Expanded(
          flex: 20,
          child: Text('Кол-во', textAlign: TextAlign.right, style: style),
        ),
        Expanded(
          flex: 20,
          child: Text('Итого', textAlign: TextAlign.right, style: style),
        ),
      ],
    );
  }
}

class _ReceiptProductRow extends StatelessWidget {
  const _ReceiptProductRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w400,
      height: 1.06,
    );
    final name = _receiptProductName(item);
    final quantity = _formatQuantity(
      _firstExistingValue(item, const ['quantity', 'qty', 'count']),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 38, child: Text(name, style: style)),
          Expanded(
            flex: 22,
            child: Text(
              _formatDecimal(
                _firstExistingValue(item, const [
                  'price',
                  'selling_price',
                  'unit_price',
                ]),
              ),
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
          Expanded(
            flex: 20,
            child: Text(quantity, textAlign: TextAlign.right, style: style),
          ),
          Expanded(
            flex: 20,
            child: Text(
              _formatDecimal(
                _firstExistingValue(item, const [
                  'total_price',
                  'total',
                  'total_amount',
                  'amount',
                  'sum',
                ]),
              ),
              textAlign: TextAlign.right,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptSubsection extends StatelessWidget {
  const _ReceiptSubsection({
    required this.title,
    required this.items,
    required this.valueKeys,
  });

  final String title;
  final List<Map<String, dynamic>> items;
  final List<String> valueKeys;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      height: 1.1,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: style?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _displayName(item, const ['number', 'name', 'id']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                Text(
                  _formatMoney(_firstExistingValue(item, valueKeys)),
                  textAlign: TextAlign.right,
                  style: style?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ReceiptSummaryRow extends StatelessWidget {
  const _ReceiptSummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      height: 1.1,
    );

    return Container(
      height: 54,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE1E1E1))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: style?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          Text(value, textAlign: TextAlign.right, style: style),
        ],
      ),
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
      color: const Color(0xFFFFF7F2),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Не удалось загрузить данные',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xFF8A3A27),
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(message),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionItem<T> {
  const _OptionItem(this.label, this.value);

  final String label;
  final T value;
}

T? _firstOrNull<T>(List<T> items) => items.isEmpty ? null : items.first;

String? _stringId(dynamic value) {
  if (value == null) {
    return null;
  }
  final raw = value.toString().trim();
  return raw.isEmpty ? null : raw;
}

String? _entityId(Map<String, dynamic> item, List<String> keys) {
  for (final key in keys) {
    final value = _stringId(item[key]);
    if (value != null) {
      return value;
    }
  }
  return null;
}

String? _accountId(Map<String, dynamic> pos) {
  final direct = _entityId(pos, const [
    'account_id',
    'cash_account_id',
    'payment_account_id',
  ]);
  if (direct != null) {
    return direct;
  }

  for (final key in const ['account', 'cash_account', 'payment_account']) {
    final value = pos[key];
    if (value is Map) {
      final nested = _entityId(Map<String, dynamic>.from(value), const ['id']);
      if (nested != null) {
        return nested;
      }
    }
  }
  return null;
}

String? _saleId(Map<String, dynamic> sale) => _entityId(sale, const ['id']);

String _displayName(Map<String, dynamic> item, List<String> keys) {
  final value = _firstExistingValue(item, keys);
  final formatted = _formatPlain(value);
  return formatted == '0' ? 'Без названия' : formatted;
}

String _receiptNumber(Map<String, dynamic> sale) {
  final value = _firstExistingValue(sale, const [
    'number',
    'sale_number',
    'check_number',
    'receipt_number',
    'id',
  ]);
  final formatted = _formatPlain(value);
  if (formatted == '0') {
    return '№';
  }
  final digits = formatted.replaceAll(RegExp(r'\D'), '');
  final shortNumber =
      digits.length > 9 ? digits.substring(digits.length - 9) : digits;
  if (shortNumber.isNotEmpty) {
    return '№$shortNumber';
  }
  return formatted.startsWith('N') || formatted.startsWith('№')
      ? formatted
      : '№$formatted';
}

String _cashierName(Map<String, dynamic> sale) {
  final direct = _firstExistingValue(sale, const [
    'cashier_name',
    'employee_name',
    'seller_name',
    'manager_name',
    'waiter_name',
    'user_name',
    'created_by',
  ]);
  if (direct != null) {
    return _formatPlain(direct);
  }

  for (final key in const [
    'cashier',
    'employee',
    'seller',
    'manager',
    'user',
  ]) {
    final value = sale[key];
    if (value is Map) {
      final nested = _firstExistingValue(
        Map<String, dynamic>.from(value),
        const ['name', 'full_name', 'username'],
      );
      if (nested != null) {
        return _formatPlain(nested);
      }
    }
  }

  return '';
}

List<Map<String, dynamic>> _receiptItems(Map<String, dynamic> sale) {
  for (final key in const [
    'items',
    'products',
    'sale_items',
    'check_items',
    'positions',
    'details',
    'goods',
  ]) {
    final raw = sale[key];
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
  }
  return const [];
}

List<Map<String, dynamic>> _receiptPayments(Map<String, dynamic> sale) {
  final raw = sale['payments'];
  if (raw is! List) {
    return const [];
  }
  return raw
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

List<Map<String, dynamic>> _receiptRefunds(Map<String, dynamic> sale) {
  final raw = sale['refunds'];
  if (raw is! List) {
    return const [];
  }
  return raw
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

num _sumAmount(List<Map<String, dynamic>> items) {
  num total = 0;
  for (final item in items) {
    total +=
        _asNum(
          _firstExistingValue(item, const ['amount', 'total_amount', 'sum']),
        ) ??
        0;
  }
  return total;
}

String _receiptProductName(Map<String, dynamic> item) {
  final direct = _firstExistingValue(item, const [
    'name',
    'product_name',
    'item_name',
    'title',
  ]);
  if (direct != null) {
    return _formatPlain(direct);
  }

  final product = item['product'];
  if (product is Map) {
    final nested = _firstExistingValue(
      Map<String, dynamic>.from(product),
      const ['name', 'title'],
    );
    if (nested != null) {
      return _formatPlain(nested);
    }
  }
  return 'Товар';
}

dynamic _firstExistingValue(Map<String, dynamic> item, List<String> keys) {
  for (final key in keys) {
    final value = item[key];
    if (value != null && value.toString().trim().isNotEmpty) {
      return value;
    }
  }
  return null;
}

String _formatReceiptDate(dynamic value) {
  if (value == null) {
    return '';
  }
  final parsedDate = value is DateTime ? value : DateTime.tryParse('$value');
  if (parsedDate == null) {
    return '$value';
  }
  return DateFormat('dd.MM, HH:mm', 'ru_RU').format(parsedDate.toLocal());
}

String _formatMoney(dynamic value) => '${_formatDecimal(value)}₸';

String _formatDecimal(dynamic value) {
  final parsed = _asNum(value);
  if (parsed == null) {
    return '0';
  }
  if (parsed == parsed.roundToDouble()) {
    return parsed.toStringAsFixed(0);
  }
  return parsed.toStringAsFixed(2).replaceAll('.', ',');
}

String _formatQuantity(dynamic value) {
  final parsed = _asNum(value);
  if (parsed == null) {
    return _formatPlain(value);
  }
  if (parsed == parsed.roundToDouble()) {
    return parsed.toStringAsFixed(0);
  }
  return parsed.toString().replaceAll('.', ',');
}

String _formatWarehouseQuantity(Map<String, dynamic> item) {
  final quantity = _asNum(
    _firstExistingValue(item, const [
      'quantity',
      'stock_quantity',
      'stock_qty',
      'remainder',
      'balance',
    ]),
  );
  final unit = _formatWarehouseUnit(
    _firstExistingValue(item, const [
      'unit_name',
      'unit',
      'measure_name',
      'measurement',
      'measurement_unit',
    ]),
  );

  if (quantity == null) {
    final raw = _formatPlain(
      _firstExistingValue(item, const [
        'quantity',
        'stock_quantity',
        'stock_qty',
        'remainder',
        'balance',
      ]),
    );
    return unit.isEmpty ? raw : '$raw $unit';
  }

  final formatted =
      _usesFractionalWarehouseUnit(unit)
          ? quantity.toStringAsFixed(3)
          : quantity == quantity.roundToDouble()
          ? quantity.toStringAsFixed(0)
          : quantity.toStringAsFixed(3);
  final value = formatted.replaceAll('.', ',');
  return unit.isEmpty ? value : '$value $unit';
}

String _formatWarehouseUnit(dynamic value) {
  if (value == null) {
    return '';
  }
  final raw = value.toString().trim();
  if (raw.isEmpty) {
    return '';
  }
  final lower = raw.toLowerCase();
  if (lower == 'kg' || lower == 'кг') {
    return 'кг';
  }
  if (lower == 'l' || lower == 'lt' || lower == 'литр' || lower == 'л') {
    return 'л';
  }
  if (lower == 'pcs' || lower == 'pc' || lower == 'шт' || lower == 'штука') {
    return 'шт.';
  }
  return raw;
}

bool _usesFractionalWarehouseUnit(String unit) {
  final lower = unit.toLowerCase();
  return lower == 'кг' || lower == 'л';
}

String _formatPlain(dynamic value) {
  if (value == null) {
    return '0';
  }
  if (value is num) {
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString().replaceAll('.', ',');
  }
  return value.toString();
}

num? _asNum(dynamic value) {
  if (value is num) {
    return value;
  }
  if (value == null) {
    return null;
  }
  return num.tryParse(value.toString().replaceAll(',', '.'));
}

String _formatValue(dynamic value) {
  if (value == null) {
    return '0';
  }
  if (value is num) {
    return formatWithSpaces(value);
  }
  final raw = value.toString();
  final parsedDate = DateTime.tryParse(raw);
  if (parsedDate != null) {
    return DateFormat('d MMM HH:mm', 'ru_RU').format(parsedDate.toLocal());
  }
  return raw;
}
