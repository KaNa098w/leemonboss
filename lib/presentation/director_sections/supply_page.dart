import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../features/invoice_scan/invoice_scan_page.dart';
import '../../core/di/injection.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/product_barcode.dart';
import '../../data/datasources/local/auth_local_data_source.dart';
import '../../domain/entities/director_organization.dart';
import '../../domain/entities/director_store.dart';
import '../widgets/barcode_scanner_page.dart';
import '../widgets/blue_filter_button.dart';
import '../widgets/classic_date_picker_theme.dart';
import 'widgets/supply_entry_sheet.dart';

export 'widgets/supply_entry_sheet.dart'
    show SupplyEntryMode, chooseSupplyEntryMode;

class SupplyPage extends StatefulWidget {
  const SupplyPage({
    super.key,
    required this.organization,
    this.selectedStore,
    this.initialMode,
  });

  final DirectorOrganization organization;
  final DirectorStore? selectedStore;
  final SupplyEntryMode? initialMode;

  @override
  State<SupplyPage> createState() => _SupplyPageState();
}

class _SupplyPageState extends State<SupplyPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _dateFormatter = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _supplies = const [];
  Map<String, dynamic> _summary = const {};

  @override
  void initState() {
    super.initState();
    _loadSupplies();
    if (widget.initialMode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openCreateSupply(mode: widget.initialMode);
      });
    }
  }

  Future<void> _loadSupplies() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/supplies',
        query: {
          'organization_id': widget.organization.id,
          if (widget.selectedStore != null)
            'store_id': widget.selectedStore!.id,
          'perPage': 50,
        },
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _supplies = _dataList(response);
        _summary = _responseMap(response, 'summary');
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить приемки: $error');
    }
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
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
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, String> _headers(String token) {
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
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

  Future<void> _openCreateSupply({SupplyEntryMode? mode}) async {
    final selectedMode = mode ?? await chooseSupplyEntryMode(context);
    if (!mounted || selectedMode == null) return;
    final shouldReload = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder:
            (_) => _SupplyFormPage(
              organization: widget.organization,
              selectedStore: widget.selectedStore,
              initialScanSource: switch (selectedMode) {
                SupplyEntryMode.manual => null,
                SupplyEntryMode.scanner => ImageSource.camera,
                SupplyEntryMode.gallery => ImageSource.gallery,
              },
            ),
      ),
    );
    if (shouldReload == true && mounted) {
      _loadSupplies();
    }
  }

  Future<void> _openSupplyDetail(Map<String, dynamic> supply) async {
    final supplyId = _entityId(supply, const ['id', 'supply_id']);
    if (supplyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть приемку')),
      );
      return;
    }

    final shouldReload = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder:
            (_) => _SupplyDetailPage(
              organization: widget.organization,
              selectedStore: widget.selectedStore,
              supplyId: supplyId,
            ),
      ),
    );
    if (shouldReload == true && mounted) {
      _loadSupplies();
    }
  }

  String _supplyTitle(Map<String, dynamic> supply) {
    final number = _formatPlain(
      _firstExistingValue(supply, const ['number', 'document_number', 'id']),
    );
    return number == '0' ? 'Приемка' : 'Приемка №$number';
  }

  String _supplyDate(Map<String, dynamic> supply) {
    final raw = _firstExistingValue(supply, const [
      'date',
      'created_at',
      'createdAt',
    ]);
    if (raw == null) {
      return 'Дата не указана';
    }
    final parsed = DateTime.tryParse(raw.toString());
    return parsed == null ? raw.toString() : _dateFormatter.format(parsed);
  }

  bool _supplyCompleted(Map<String, dynamic> supply) {
    final raw = _firstExistingValue(supply, const ['completed', 'status']);
    if (raw is bool) {
      return raw;
    }
    final text = raw?.toString().toLowerCase().trim();
    return text == 'true' ||
        text == 'completed' ||
        text == 'done' ||
        text == '1';
  }

  String _supplySubtitle(Map<String, dynamic> supply) {
    final supplier = _displayValue(supply, const ['supplier_name', 'supplier']);
    final warehouse = _displayValue(supply, const [
      'warehouse_name',
      'warehouse',
    ]);
    final parts = [
      if (supplier != 'Без названия') supplier,
      if (warehouse != 'Без названия') warehouse,
    ];
    return parts.isEmpty ? _supplyDate(supply) : parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _SupplyAppBar(title: 'Приемки'),
      body: SafeArea(
        top: false,
        child:
            _isLoading
                ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFF173729)),
                )
                : _errorMessage != null
                ? _SupplyError(message: _errorMessage!, onRetry: _loadSupplies)
                : RefreshIndicator(
                  color: const Color(0xFF173729),
                  onRefresh: _loadSupplies,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _openCreateSupply,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text(
                            'Создать приемку',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _SupplySummaryGrid(summary: _summary),
                      const SizedBox(height: 18),
                      Text('Приемки', style: titleStyle),
                      const SizedBox(height: 10),
                      if (_supplies.isEmpty)
                        _SupplyEmptyCard(text: 'Приемки пока не созданы')
                      else
                        for (final supply in _supplies) ...[
                          _SupplyListCard(
                            title: _supplyTitle(supply),
                            date: _supplyDate(supply),
                            subtitle: _supplySubtitle(supply),
                            completed: _supplyCompleted(supply),
                            itemsCount: _asInt(
                              _firstExistingValue(supply, const [
                                'items_count',
                              ]),
                            ),
                            amount: _firstExistingValue(supply, const [
                              'products_total_arrival',
                              'total_arrival',
                              'amount_arrival',
                            ]),
                            unpaidAmount: _asDouble(
                              _firstExistingValue(supply, const [
                                'document_unpaid_amount',
                              ]),
                            ),
                            onTap: () => _openSupplyDetail(supply),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
      ),
    );
  }
}

class _SupplyFormPage extends StatefulWidget {
  const _SupplyFormPage({
    required this.organization,
    this.selectedStore,
    this.supplyId,
    this.initialSupply,
    this.initialScanSource,
  });

  final DirectorOrganization organization;
  final DirectorStore? selectedStore;
  final String? supplyId;
  final ImageSource? initialScanSource;
  final Map<String, dynamic>? initialSupply;

  @override
  State<_SupplyFormPage> createState() => _SupplyFormPageState();
}

class _SupplyDetailPage extends StatefulWidget {
  const _SupplyDetailPage({
    required this.organization,
    this.selectedStore,
    required this.supplyId,
  });

  final DirectorOrganization organization;
  final DirectorStore? selectedStore;
  final String supplyId;

  @override
  State<_SupplyDetailPage> createState() => _SupplyDetailPageState();
}

class _SupplyDetailPageState extends State<_SupplyDetailPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _dateFormatter = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic> _supply = const {};
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _loadSupply();
  }

  Future<void> _loadSupply() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/supplies/${widget.supplyId}',
        query: {'organization_id': widget.organization.id},
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _supply = _responseData(response);
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить приемку: $error');
    }
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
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
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, String> _headers(String token) {
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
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

  String get _title {
    final number = _formatPlain(
      _firstExistingValue(_supply, const ['number', 'document_number', 'id']),
    );
    return number == '0' ? 'Приемка' : 'Приемка №$number';
  }

  String get _dateText {
    final raw = _firstExistingValue(_supply, const ['date', 'created_at']);
    if (raw == null) {
      return 'Дата не указана';
    }
    final parsed = DateTime.tryParse(raw.toString());
    return parsed == null ? raw.toString() : _dateFormatter.format(parsed);
  }

  bool get _completed {
    final raw = _firstExistingValue(_supply, const ['completed', 'status']);
    if (raw is bool) {
      return raw;
    }
    final text = raw?.toString().toLowerCase().trim();
    return text == 'true' ||
        text == 'completed' ||
        text == 'done' ||
        text == '1';
  }

  Future<void> _openEditSupply() async {
    final shouldReload = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder:
            (_) => _SupplyFormPage(
              organization: widget.organization,
              selectedStore: widget.selectedStore,
              supplyId: widget.supplyId,
              initialSupply: _supply,
            ),
      ),
    );
    if (shouldReload == true && mounted) {
      _changed = true;
      await _loadSupply();
    }
  }

  Future<void> _openAddPayment() async {
    final shouldReload = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder:
            (_) => _SupplyExistingPaymentPage(
              organizationId: widget.organization.id,
              supplyId: widget.supplyId,
              initialAmount: _asDouble(_supply['document_unpaid_amount']),
            ),
      ),
    );
    if (shouldReload == true && mounted) {
      _changed = true;
      await _loadSupply();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _SupplyAppBar(title: _title),
        body: SafeArea(
          top: false,
          child:
              _isLoading
                  ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF173729)),
                  )
                  : _errorMessage != null
                  ? _SupplyError(message: _errorMessage!, onRetry: _loadSupply)
                  : RefreshIndicator(
                    color: const Color(0xFF173729),
                    onRefresh: _loadSupply,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        _SupplyDetailHeader(
                          date: _dateText,
                          supplier: _displayValue(_supply, const [
                            'supplier_name',
                            'supplier',
                          ]),
                          warehouse: _displayValue(_supply, const [
                            'warehouse_name',
                            'warehouse',
                          ]),
                          note: _formatPlain(_supply['note']),
                          completed: _completed,
                          isCreditPurchase: _asBool(
                            _firstExistingValue(_supply, const [
                              'is_credit_purchase',
                            ]),
                          ),
                          onEdit: _completed ? null : _openEditSupply,
                        ),
                        const SizedBox(height: 14),
                        _SupplyDetailTotals(supply: _supply),
                        const SizedBox(height: 18),
                        _SupplyDetailItems(
                          items: _nestedDataList(_supply, 'items'),
                        ),
                        const SizedBox(height: 18),
                        _SupplyDetailPayments(
                          payments: _nestedDataList(_supply, 'payments'),
                          unpaidAmount: _asDouble(
                            _supply['document_unpaid_amount'],
                          ),
                          onAddPayment: _completed ? _openAddPayment : null,
                        ),
                      ],
                    ),
                  ),
        ),
      ),
    );
  }
}

class _SupplyExistingPaymentPage extends StatefulWidget {
  const _SupplyExistingPaymentPage({
    required this.organizationId,
    required this.supplyId,
    required this.initialAmount,
  });

  final String organizationId;
  final String supplyId;
  final double initialAmount;

  @override
  State<_SupplyExistingPaymentPage> createState() =>
      _SupplyExistingPaymentPageState();
}

class _SupplyExistingPaymentPageState
    extends State<_SupplyExistingPaymentPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _paymentDateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');
  late final TextEditingController _amountController;
  final _commentController = TextEditingController(text: 'Оплата приемки');

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _accounts = const [];
  Map<String, dynamic>? _account;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text:
          widget.initialAmount > 0
              ? _numberInputText(widget.initialAmount)
              : '',
    );
    _loadAccounts();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/accounts',
        query: {'organization_id': widget.organizationId, 'perPage': 50},
      );
      if (!mounted) {
        return;
      }
      final accounts = _dataList(response);
      setState(() {
        _accounts = accounts;
        _account = accounts.isEmpty ? null : accounts.first;
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить счета: $error');
    }
  }

  Future<void> _submit() async {
    final accountId =
        _account == null ? null : _entityId(_account!, const ['id']);
    final amount = _asDouble(_amountController.text.replaceAll(',', '.'));

    if (accountId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите счет')));
      return;
    }
    if (amount <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Введите сумму оплаты')));
      return;
    }
    if (widget.initialAmount > 0 && amount > widget.initialAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сумма оплаты больше остатка')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final token = await _requireToken();
      await _postMap(
        token: token,
        path: '/api/director/supplies/${widget.supplyId}/payments',
        data: {
          'organization_id': widget.organizationId,
          'account_id': accountId,
          'amount': amount,
          'date': _paymentDateFormatter.format(DateTime.now()),
          'comment': _commentController.text.trim(),
        },
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Платеж добавлен')));
      Navigator.of(context).pop(true);
    } on AppException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось добавить платеж: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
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
        options: Options(headers: _headers(token)),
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
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, String> _headers(String token) {
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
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

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _SupplyAppBar(title: 'Новый платеж'),
        body: SafeArea(
          top: false,
          child:
              _isLoading
                  ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF173729)),
                  )
                  : _errorMessage != null
                  ? _SupplyError(
                    message: _errorMessage!,
                    onRetry: _loadAccounts,
                  )
                  : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAFAFA),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFE5E5E5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Данные платежа',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium?.copyWith(
                                    color: const Color(0xFF202124),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (widget.initialAmount > 0)
                                  _SupplyTinyBadge(
                                    text:
                                        'Остаток ${_formatMoney(widget.initialAmount)}',
                                    color: const Color(0xFFD93025),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 15),
                            _SupplyDropdown<Map<String, dynamic>>(
                              label: 'Счет',
                              value:
                                  _accounts.contains(_account)
                                      ? _account
                                      : null,
                              items: _accounts,
                              itemLabel:
                                  (account) =>
                                      _displayValue(account, const ['name']),
                              onChanged:
                                  (account) =>
                                      setState(() => _account = account),
                            ),
                            const SizedBox(height: 15),
                            TextField(
                              controller: _amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _supplyInputDecoration(
                                'Сумма',
                                suffixText: '₸',
                              ),
                            ),
                            const SizedBox(height: 15),
                            TextField(
                              controller: _commentController,
                              minLines: 2,
                              maxLines: 3,
                              decoration: _supplyInputDecoration('Комментарий'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: _isSubmitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF173729),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          icon:
                              _isSubmitting
                                  ? const SizedBox.shrink()
                                  : const Icon(Icons.add_card_outlined),
                          label:
                              _isSubmitting
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                  : const Text(
                                    'Добавить платеж',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }
}

class _SupplyFormPageState extends State<_SupplyFormPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _payloadDateFormatter = DateFormat('yyyy-MM-dd');
  final _paymentDateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');
  final _noteController = TextEditingController();

  bool _isLoading = true;
  bool _isSubmittingDraft = false;
  bool _isSubmittingComplete = false;
  bool _isCreditPurchase = false;
  bool _payAfterComplete = false;
  String? _errorMessage;
  DateTime _date = DateTime.now();
  DirectorStore? _store;
  Map<String, dynamic>? _warehouse;
  Map<String, dynamic>? _supplier;
  List<Map<String, dynamic>> _warehouses = const [];
  List<Map<String, dynamic>> _suppliers = const [];
  List<Map<String, dynamic>> _accounts = const [];
  final List<_SupplyItemDraft> _items = [];
  final List<_SupplyPaymentDraft> _payments = [];
  bool _initialSupplyApplied = false;

  bool get _isEditing => widget.supplyId != null;

  @override
  void initState() {
    super.initState();
    final initialStoreId =
        widget.initialSupply == null
            ? null
            : _entityId(widget.initialSupply!, const ['store_id']) ??
                _entityId(_responseMap(widget.initialSupply!, 'store'), const [
                  'id',
                ]);
    _store =
        widget.selectedStore ??
        _findStoreById(widget.organization.stores, initialStoreId) ??
        _firstActiveStore(widget.organization.stores);
    _loadLookups();
    if (widget.initialScanSource != null && !_isEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scanInvoice(source: widget.initialScanSource!);
      });
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    for (final payment in _payments) {
      payment.dispose();
    }
    super.dispose();
  }

  Future<void> _loadLookups() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _warehouse = null;
      _supplier = null;
    });

    try {
      final token = await _requireToken();
      final warehouseResponse = await _getMap(
        token: token,
        path: '/api/director/warehouses',
        query: {
          'organization_id': widget.organization.id,
          if (_store != null) 'store_id': _store!.id,
        },
      );
      final supplierResponse = await _getMap(
        token: token,
        path: '/api/director/suppliers',
        query: {
          'organization_id': widget.organization.id,
          if (_store != null) 'store_id': _store!.id,
          'perPage': 50,
        },
      );
      final accountResponse = await _getMap(
        token: token,
        path: '/api/director/accounts',
        query: {'organization_id': widget.organization.id, 'perPage': 50},
      );
      if (!mounted) {
        return;
      }
      final warehouses = _dataList(warehouseResponse);
      final suppliers = _dataList(supplierResponse);
      final accounts = _dataList(accountResponse);
      setState(() {
        _warehouses = warehouses;
        _suppliers = suppliers;
        _accounts = accounts;
        _applyInitialSupply(warehouses: warehouses, suppliers: suppliers);
        for (final payment in _payments) {
          payment.account ??= accounts.isEmpty ? null : accounts.first;
        }
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить данные для приемки: $error');
    }
  }

  void _applyInitialSupply({
    required List<Map<String, dynamic>> warehouses,
    required List<Map<String, dynamic>> suppliers,
  }) {
    final supply = _initialSupplyApplied ? null : widget.initialSupply;
    if (supply == null) {
      _warehouse = warehouses.isEmpty ? null : warehouses.first;
      _supplier = suppliers.isEmpty ? null : suppliers.first;
      return;
    }

    final storeId =
        _entityId(supply, const ['store_id']) ??
        _entityId(_responseMap(supply, 'store'), const ['id']);
    if (storeId != null) {
      _store =
          _findStoreById(widget.organization.stores, storeId) ??
          widget.selectedStore ??
          _store;
    }

    final warehouseId =
        _entityId(supply, const ['warehouse_id']) ??
        _entityId(_responseMap(supply, 'warehouse'), const ['id']);
    final supplierId =
        _entityId(supply, const ['supplier_id']) ??
        _entityId(_responseMap(supply, 'supplier'), const ['id']);
    _warehouse =
        _findMapById(warehouses, warehouseId, const ['id', 'warehouse_id']) ??
        (warehouses.isEmpty ? null : warehouses.first);
    _supplier =
        _findMapById(suppliers, supplierId, const ['id']) ??
        (suppliers.isEmpty ? null : suppliers.first);

    final parsedDate = DateTime.tryParse(_formatPlain(supply['date']));
    if (parsedDate != null) {
      _date = parsedDate;
    }
    final note = _formatPlain(supply['note']);
    _noteController.text = note == '0' ? '' : note;
    _isCreditPurchase = _asBool(supply['is_credit_purchase']);

    for (final item in _items) {
      item.dispose();
    }
    _items
      ..clear()
      ..addAll(
        _nestedDataList(supply, 'items').map(_SupplyItemDraft.fromSupplyItem),
      );
    _initialSupplyApplied = true;
  }

  Future<void> _submit({required bool completed}) async {
    final store = _store;
    final supplierId =
        _supplier == null ? null : _entityId(_supplier!, const ['id']);
    final warehouseId =
        _warehouse == null
            ? null
            : _entityId(_warehouse!, const ['id', 'warehouse_id']);

    if (store == null || supplierId == null || warehouseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Выберите магазин, склад и поставщика')),
      );
      return;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Добавьте товары')));
      return;
    }
    for (final item in _items) {
      if (item.quantity <= 0 || item.arrivalPrice < 0 || item.price < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Проверьте количество и цены товаров')),
        );
        return;
      }
    }
    if (completed && _payAfterComplete && !_isCreditPurchase) {
      if (!_paymentsValid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Проверьте счета и суммы оплат')),
        );
        return;
      }
      if (_paymentsTotal > _totalAmount) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Сумма оплаты не может быть больше суммы приемки'),
          ),
        );
        return;
      }
    }

    setState(() {
      if (completed) {
        _isSubmittingComplete = true;
      } else {
        _isSubmittingDraft = true;
      }
    });

    try {
      final token = await _requireToken();
      final data = <String, dynamic>{
        'date': _payloadDateFormatter.format(_date),
        'supplier_id': supplierId,
        'warehouse_id': warehouseId,
        'note': _noteController.text.trim(),
        'completed': completed,
        'is_credit_purchase': _isCreditPurchase,
        'organization_id': widget.organization.id,
        'store_id': store.id,
        'items': _items.map((item) => item.toJson()).toList(),
      };
      final requestNumber = _formatPlain(widget.initialSupply?['number']);
      if (_isEditing && requestNumber != '0') {
        data['number'] = requestNumber;
      }
      final response =
          _isEditing
              ? await _putMap(
                token: token,
                path: '/api/director/supplies/${widget.supplyId}',
                data: data,
              )
              : await _postMap(
                token: token,
                path: '/api/director/supplies',
                data: data,
              );
      if (!mounted) {
        return;
      }
      final supplyData = _responseData(response);
      if (completed && _payAfterComplete && !_isCreditPurchase) {
        final supplyId =
            widget.supplyId ?? _entityId(supplyData, const ['id', 'supply_id']);
        if (supplyId == null) {
          throw const AppException(
            message: 'Приемка создана, но не удалось создать оплату.',
          );
        }
        for (final payment in _payments) {
          final accountId =
              payment.account == null
                  ? null
                  : _entityId(payment.account!, const ['id']);
          if (accountId == null) {
            throw const AppException(
              message: 'Приемка создана, но не удалось создать оплату.',
            );
          }
          await _postMap(
            token: token,
            path: '/api/director/supplies/$supplyId/payments',
            data: {
              'organization_id': widget.organization.id,
              'account_id': accountId,
              'amount': payment.amount,
              'date': _paymentDateFormatter.format(DateTime.now()),
              'comment': payment.commentController.text.trim(),
            },
          );
          if (!mounted) {
            return;
          }
        }
      }
      final number = _formatPlain(
        _firstExistingValue(supplyData, const ['number']) ??
            (_isEditing ? requestNumber : null),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            completed
                ? 'Приемка завершена${number == '0' ? '' : ' №$number'}${_payAfterComplete && !_isCreditPurchase ? ', оплата создана' : ''}'
                : 'Приемка сохранена${number == '0' ? '' : ' №$number'}',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } on AppException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Не удалось сохранить: $error')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmittingDraft = false;
          _isSubmittingComplete = false;
        });
      }
    }
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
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
        options: Options(headers: _headers(token)),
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
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Future<Map<String, dynamic>> _putMap({
    required String token,
    required String path,
    required Map<String, dynamic> data,
  }) async {
    try {
      final response = await _apiClient.dio.put<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, String> _headers(String token) {
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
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

  void _addProduct(Map<String, dynamic> product) {
    final productId = _entityId(product, const ['id', 'product_id']);
    if (productId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось прочитать товар')),
      );
      return;
    }
    if (_items.any((item) => item.productId == productId)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Товар уже добавлен')));
      return;
    }
    setState(() => _items.add(_SupplyItemDraft.fromProduct(product)));
    _syncFirstPaymentAmountIfNeeded();
  }

  void _removeItem(_SupplyItemDraft item) {
    setState(() => _items.remove(item));
    item.dispose();
  }

  double get _totalAmount =>
      _items.fold(0, (sum, item) => sum + item.quantity * item.arrivalPrice);

  double get _paymentsTotal =>
      _payments.fold(0, (sum, payment) => sum + payment.amount);

  double get _paymentRemaining {
    final remaining = _totalAmount - _paymentsTotal;
    return remaining > 0 ? remaining : 0;
  }

  bool get _hasRequiredDocument {
    final warehouseId =
        _warehouse == null
            ? null
            : _entityId(_warehouse!, const ['id', 'warehouse_id']);
    final supplierId =
        _supplier == null ? null : _entityId(_supplier!, const ['id']);
    return _store != null && warehouseId != null && supplierId != null;
  }

  bool get _itemsValid {
    if (_items.isEmpty) {
      return false;
    }
    return _items.every(
      (item) => item.quantity > 0 && item.arrivalPrice >= 0 && item.price >= 0,
    );
  }

  bool get _paymentsValid {
    if (!_payAfterComplete || _isCreditPurchase) {
      return true;
    }
    if (_payments.isEmpty || _totalAmount <= 0) {
      return false;
    }
    return _payments.every((payment) {
          final accountId =
              payment.account == null
                  ? null
                  : _entityId(payment.account!, const ['id']);
          return accountId != null && payment.amount > 0;
        }) &&
        _paymentsTotal <= _totalAmount;
  }

  bool get _canComplete =>
      _hasRequiredDocument && _itemsValid && _paymentsValid;

  void _syncFirstPaymentAmountIfNeeded() {
    if (_payments.length == 1 &&
        _payments.first.amountController.text.trim().isEmpty &&
        _totalAmount > 0) {
      _payments.first.amountController.text = _numberInputText(_totalAmount);
    }
  }

  void _setPayAfterComplete(bool value) {
    setState(() {
      _payAfterComplete = value;
      if (value && _payments.isEmpty) {
        _payments.add(
          _SupplyPaymentDraft(
            account: _accounts.isEmpty ? null : _accounts.first,
            amount: _totalAmount,
          ),
        );
      }
    });
  }

  void _addPaymentForRemaining() {
    final remaining = _paymentRemaining;
    if (remaining <= 0) {
      return;
    }
    setState(() {
      _payments.add(
        _SupplyPaymentDraft(
          account: _accounts.isEmpty ? null : _accounts.first,
          amount: remaining,
        ),
      );
    });
  }

  void _removePayment(_SupplyPaymentDraft payment) {
    setState(() => _payments.remove(payment));
    payment.dispose();
  }

  Future<List<Map<String, dynamic>>> _searchInvoiceProducts(String name) async {
    final token = await _requireToken();
    final products = <Map<String, dynamic>>[];
    const perPage = 20;
    for (var page = 1; page <= 50; page++) {
      if (!mounted) throw StateError('Форма закрыта');
      final response = await _getMap(
        token: token,
        path: '/api/director/products',
        query: {
          'organization_id': widget.organization.id,
          'search': name,
          'perPage': perPage,
          'page': page,
        },
      );
      final items = _dataList(response);
      products.addAll(items);
      final meta = _responseMap(response, 'meta');
      final lastPage = int.tryParse('${meta['last_page']}');
      if (lastPage != null ? page >= lastPage : items.length < perPage) {
        return products;
      }
    }
    // Incomplete results cannot establish that a name uniquely identifies a product.
    throw StateError('Поиск вернул слишком много результатов');
  }

  Future<void> _scanInvoice({ImageSource source = ImageSource.camera}) async {
    if (_isSubmittingDraft || _isSubmittingComplete) return;
    final imported = await Navigator.of(context).push<List<InvoiceImportItem>>(
      MaterialPageRoute(
        builder:
            (_) => InvoiceScanPage(
              initialSource: source,
              searchProducts: _searchInvoiceProducts,
              existingProductIds: _items.map((item) => item.productId).toSet(),
              pickProduct:
                  (context, query, ids) =>
                      Navigator.of(context).push<Map<String, dynamic>>(
                        MaterialPageRoute(
                          builder:
                              (_) => _SupplyProductPickerPage(
                                organizationId: widget.organization.id,
                                selectedProductIds: ids,
                                initialQuery: query,
                              ),
                        ),
                      ),
            ),
      ),
    );
    if (!mounted || imported == null || imported.isEmpty) return;
    setState(() {
      for (final item in imported) {
        final id = _entityId(item.product, const ['id', 'product_id']);
        if (id == null || _items.any((existing) => existing.productId == id)) {
          continue;
        }
        final draft = _SupplyItemDraft.fromProduct(item.product);
        draft.quantityController.text = _numberInputText(item.quantity);
        // Preserve precision for per-unit discounts; existing form remains editable.
        draft.arrivalPriceController.text = item.price.toString();
        _items.add(draft);
      }
    });
    _syncFirstPaymentAmountIfNeeded();
  }

  Future<void> _openProductPicker() async {
    final product = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(
        builder:
            (_) => _SupplyProductPickerPage(
              organizationId: widget.organization.id,
              selectedProductIds: _items.map((item) => item.productId).toSet(),
            ),
      ),
    );
    if (product != null && mounted) {
      _addProduct(product);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _SupplyAppBar(
          title: _isEditing ? 'Редактирование приемки' : 'Новая приемка',
        ),
        body: SafeArea(
          top: false,
          child:
              _isLoading
                  ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF173729)),
                  )
                  : _errorMessage != null
                  ? _SupplyError(message: _errorMessage!, onRetry: _loadLookups)
                  : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _SupplyDocumentCard(
                        dateText: DateFormat('dd.MM.yyyy').format(_date),
                        organizationName: widget.organization.name,
                        store: _store,
                        stores: widget.organization.stores,
                        storeLocked: widget.selectedStore != null,
                        warehouse: _warehouse,
                        warehouses: _warehouses,
                        supplier: _supplier,
                        suppliers: _suppliers,
                        noteController: _noteController,
                        isCreditPurchase: _isCreditPurchase,
                        onDateTap: _pickDate,
                        onStoreChanged: (store) {
                          setState(() => _store = store);
                          _loadLookups();
                        },
                        onWarehouseChanged:
                            (warehouse) =>
                                setState(() => _warehouse = warehouse),
                        onSupplierChanged:
                            (supplier) => setState(() => _supplier = supplier),
                        onCreditChanged:
                            (value) => setState(() {
                              _isCreditPurchase = value;
                              if (value) {
                                _payAfterComplete = false;
                              }
                            }),
                      ),
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        onPressed:
                            _isSubmittingDraft || _isSubmittingComplete
                                ? null
                                : () async {
                                  final mode = await chooseSupplyEntryMode(
                                    context,
                                  );
                                  if (!mounted || mode == null) return;
                                  if (mode == SupplyEntryMode.manual) {
                                    await _openProductPicker();
                                  } else {
                                    await _scanInvoice(
                                      source:
                                          mode == SupplyEntryMode.gallery
                                              ? ImageSource.gallery
                                              : ImageSource.camera,
                                    );
                                  }
                                },
                        icon: const Icon(Icons.document_scanner_outlined),
                        label: const Text('Добавить по накладной'),
                      ),
                      const SizedBox(height: 8),
                      _SupplyAddProductButton(onPressed: _openProductPicker),
                      const SizedBox(height: 12),
                      _SupplyItemsList(
                        items: _items,
                        totalAmount: _totalAmount,
                        onRemove: _removeItem,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 18),
                      _SupplyPaymentCard(
                        enabled: _payAfterComplete,
                        disabled: _isCreditPurchase,
                        accounts: _accounts,
                        payments: _payments,
                        totalAmount: _totalAmount,
                        paymentsTotal: _paymentsTotal,
                        remainingAmount: _paymentRemaining,
                        onEnabledChanged: _setPayAfterComplete,
                        onAddPayment: _addPaymentForRemaining,
                        onRemovePayment: _removePayment,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 18),
                      _SupplyActions(
                        isDraftLoading: _isSubmittingDraft,
                        isCompleteLoading: _isSubmittingComplete,
                        canComplete: _canComplete,
                        onSaveDraft: () => _submit(completed: false),
                        onComplete: () => _submit(completed: true),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 3)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: _date,
      locale: const Locale('ru', 'RU'),
      builder: classicDatePickerThemeBuilder,
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _date = selected);
  }
}

class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key, required this.organizationId});

  final String organizationId;

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> {
  final _searchController = TextEditingController();
  final _apiClient = getIt<ApiClient>();
  final _auth = getIt<AuthLocalDataSource>();
  Timer? _debounce;
  List<Map<String, dynamic>> _products = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  String? _openingId;
  int _page = 1;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, dynamic> query,
  ) async {
    final token = await _auth.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    try {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        path,
        queryParameters: {'organization_id': widget.organizationId, ...query},
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Accept': 'application/json',
          },
        ),
      );
      return response.data ?? {};
    } on DioException catch (error) {
      throw AppException.fromDioException(error);
    }
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loading || _loadingMore || !_hasMore)) return;
    final generation = more ? _generation : ++_generation;
    final page = more ? _page + 1 : 1;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _loadingMore = false;
        _products = [];
        _hasMore = false;
      }
      _error = null;
    });
    try {
      final response = await _get('/api/director/products', {
        'page': page,
        'perPage': 20,
        if (_searchController.text.trim().isNotEmpty)
          'search': _searchController.text.trim(),
      });
      if (!mounted || generation != _generation) return;
      final items = _dataList(response);
      final meta = _responseMap(response, 'meta');
      final links = _responseMap(response, 'links');
      setState(() {
        _products = more ? [..._products, ...items] : items;
        _page = page;
        _hasMore =
            meta['last_page'] != null
                ? page < _asInt(meta['last_page'])
                : response.containsKey('links')
                ? links['next'] != null
                : items.length == 20;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      final message =
          error is AppException ? error.message : 'Не удалось загрузить товары';
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = message;
      });
    }
  }

  void _search(String value) {
    _debounce?.cancel();
    _generation++;
    _debounce = Timer(const Duration(milliseconds: 450), () => _load());
  }

  Future<void> _scan() async {
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (!mounted || barcode == null) return;
    _debounce?.cancel();
    _searchController.text = barcode;
    await _load();
  }

  Future<void> _open({Map<String, dynamic>? product}) async {
    if (_openingId != null) return;
    if (product != null) {
      final id = _entityId(product, const ['id', 'product_id']);
      if (id == null) return;
      setState(() => _openingId = id);
      try {
        final response = await _get('/api/director/products/$id', {});
        final details = _responseData(response);
        if (details.isEmpty) {
          throw const AppException(message: 'Не удалось загрузить товар');
        }
        product = {...product, ...details};
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is AppException
                  ? error.message
                  : 'Не удалось открыть товар',
            ),
          ),
        );
        return;
      } finally {
        if (mounted) setState(() => _openingId = null);
      }
    }
    if (!mounted) return;
    final saved = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder:
            (_) => ProductFormPage(
              organizationId: widget.organizationId,
              product: product,
            ),
      ),
    );
    if (saved != null && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const _SupplyAppBar(title: 'Товары'),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          color: const Color(0xFF173729),
          onRefresh: () => _load(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _openingId == null ? () => _open() : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Создать товар',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _SupplySearchField(
                controller: _searchController,
                isLoading: _loading,
                onChanged: _search,
                onScan: _scan,
                onSubmitted: () {
                  _debounce?.cancel();
                  _load();
                },
                onClear: () {
                  _debounce?.cancel();
                  _searchController.clear();
                  _load();
                },
              ),
              const SizedBox(height: 18),
              Text(
                'Товары',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (_loading)
                const Center(
                  child: CircularProgressIndicator(color: Color(0xFF173729)),
                )
              else ...[
                if (_error != null)
                  _SupplyError(
                    message: _error!,
                    onRetry:
                        () => _load(more: _products.isNotEmpty && _hasMore),
                  ),
                if (_error == null && _products.isEmpty)
                  _SupplyEmptyCard(
                    text:
                        _searchController.text.trim().isEmpty
                            ? 'Товары пока не созданы'
                            : 'Товары не найдены',
                  ),
                for (final product in _products) ...[
                  Material(
                    color: const Color(0xFFFAFAFA),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                      side: const BorderSide(color: Color(0xFFE5E5E5)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap:
                          _openingId == null
                              ? () => _open(product: product)
                              : null,
                      leading: const Icon(
                        Icons.shopping_bag_outlined,
                        color: Color(0xFF173729),
                      ),
                      title: Text(
                        _displayValue(product, const ['name', 'product_name']),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        [
                          if (_valueText(product, const ['barcode']).isNotEmpty)
                            _valueText(product, const ['barcode']),
                          _formatMoney(product['selling_price']),
                        ].join(' · '),
                      ),
                      trailing:
                          _openingId ==
                                  _entityId(product, const ['id', 'product_id'])
                              ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                              : const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_hasMore && _error == null)
                  TextButton(
                    onPressed: _loadingMore ? null : () => _load(more: true),
                    child: Text(_loadingMore ? 'Загрузка…' : 'Показать еще'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SupplyProductPickerPage extends StatefulWidget {
  const _SupplyProductPickerPage({
    required this.organizationId,
    required this.selectedProductIds,
    this.initialQuery = '',
  });

  final String organizationId;
  final String initialQuery;
  final Set<String> selectedProductIds;

  @override
  State<_SupplyProductPickerPage> createState() =>
      _SupplyProductPickerPageState();
}

class _SupplyProductPickerPageState extends State<_SupplyProductPickerPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  bool _isSearching = false;
  List<Map<String, dynamic>> _searchResults = const [];
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    _searchController.text = widget.initialQuery;
    if (widget.initialQuery.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchProducts();
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _scheduleSearch(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      setState(() {
        _searchGeneration++;
        _isSearching = false;
        _searchResults = const [];
      });
      return;
    }
    setState(() => _searchGeneration++);

    _searchDebounce = Timer(
      const Duration(milliseconds: 450),
      () => _searchProducts(query: query),
    );
  }

  Future<void> _searchProducts({String? query}) async {
    final searchQuery = query ?? _searchController.text.trim();
    if (searchQuery.isEmpty) {
      setState(() => _searchResults = const []);
      return;
    }
    final generation = ++_searchGeneration;
    setState(() => _isSearching = true);

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/products',
        query: {
          'organization_id': widget.organizationId,
          'search': searchQuery,
          'perPage': 20,
        },
      );
      if (!mounted || generation != _searchGeneration) {
        return;
      }
      setState(() {
        _searchResults = _dataList(response);
        _isSearching = false;
      });
    } on AppException catch (exception) {
      _showSearchError(generation, exception.message);
    } catch (error) {
      _showSearchError(generation, 'Не удалось найти товары: $error');
    }
  }

  Future<void> _openCreateProduct() async {
    final product = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(
        builder:
            (_) => ProductFormPage(
              organizationId: widget.organizationId,
              initialName: _searchController.text.trim(),
            ),
      ),
    );
    if (product != null && mounted) {
      Navigator.of(context).pop(product);
    }
  }

  Future<void> _scanSearchBarcode() async {
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const BarcodeScannerPage()),
    );
    if (barcode == null || !mounted) {
      return;
    }

    _searchDebounce?.cancel();
    _searchController.text = barcode;
    FocusManager.instance.primaryFocus?.unfocus();
    await _searchProducts(query: barcode);
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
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
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, String> _headers(String token) {
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  void _showSearchError(int generation, String message) {
    if (!mounted || generation != _searchGeneration) {
      return;
    }
    setState(() => _isSearching = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _selectProduct(Map<String, dynamic> product) {
    final productId = _entityId(product, const ['id', 'product_id']);
    if (productId != null && widget.selectedProductIds.contains(productId)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Товар уже добавлен')));
      return;
    }
    Navigator.of(context).pop(product);
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
    );

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _SupplyAppBar(title: 'Выбор товара'),
        body: SafeArea(
          top: false,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _SupplySearchField(
                controller: _searchController,
                isLoading: _isSearching,
                onChanged: _scheduleSearch,
                onScan: _scanSearchBarcode,
                onSubmitted: () {
                  _searchDebounce?.cancel();
                  FocusManager.instance.primaryFocus?.unfocus();
                  _searchProducts();
                },
                onClear: () {
                  _searchDebounce?.cancel();
                  _searchController.clear();
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() => _searchResults = const []);
                },
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _openCreateProduct,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1E88E5),
                    side: const BorderSide(
                      color: Color(0xFF1E88E5),
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  icon: const Icon(Icons.add_box_outlined),
                  label: const Text(
                    'Создать товар',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('Товары', style: titleStyle),
              const SizedBox(height: 10),
              if (_searchResults.isEmpty)
                const _SupplyEmptyCard(
                  text: 'Найдите товар по названию или коду',
                )
              else
                _SupplySearchResults(
                  items: _searchResults,
                  selectedProductIds: widget.selectedProductIds,
                  onAdd: _selectProduct,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SupplyAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _SupplyAppBar({required this.title});

  final String title;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 1);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF202124)),
      ),
      title: Text(
        title,
        style: const TextStyle(
          color: Color(0xFF202124),
          fontWeight: FontWeight.w800,
        ),
      ),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: Color(0xFFE5E5E5)),
      ),
    );
  }
}

class ProductFormPage extends StatefulWidget {
  const ProductFormPage({
    super.key,
    required this.organizationId,
    this.initialName = '',
    this.product,
  });

  final String organizationId;
  final String initialName;
  final Map<String, dynamic>? product;

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  static const _units = [
    'шт.',
    'кг.',
    'г.',
    'л.',
    'мл.',
    'м.',
    'см.',
    'мм.',
    'уп.',
    'кор.',
  ];
  static const _discountTypes = ['automatic', 'fixed', 'forbidden'];

  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _imagePicker = ImagePicker();
  final _nameController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _localBarcodeController = TextEditingController();
  final _conversionController = TextEditingController();
  final _arrivalController = TextEditingController();
  final _markupController = TextEditingController();
  final _sellingController = TextEditingController();
  final _wholesaleController = TextEditingController();
  final _discountController = TextEditingController(text: '0');

  Timer? _barcodeSearchDebounce;
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isGeneratingBarcode = false;
  bool _isSearchingBarcode = false;
  String? _errorMessage;
  String? _barcodeSearchMessage;
  String? _ntinCode;
  String _unit = 'шт.';
  String _discountType = 'automatic';
  XFile? _cover;
  Map<String, dynamic>? _category;
  List<Map<String, dynamic>> _categories = const [];
  int _barcodeSearchRequest = 0;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    _populateProduct();
    _loadCategories();
  }

  void _populateProduct() {
    final product = widget.product;
    _nameController.text =
        product == null
            ? widget.initialName
            : _valueText(product, const ['name', 'product_name', 'title']);
    if (product == null) return;

    _barcodeController.text = _valueText(product, const [
      'barcode',
      'bar_code',
    ]);
    _localBarcodeController.text = _valueText(product, const [
      'local_barcode',
      'localBarcode',
    ]);
    _conversionController.text = _numberInputText(
      _asDouble(
        _firstExistingValue(product, const ['conversion_value', 'conversion']),
      ),
    );
    _arrivalController.text = _numberInputText(
      _asDouble(
        _firstExistingValue(product, const [
          'arrival_cost',
          'arrival_price',
          'cost_price',
          'purchase_price',
        ]),
      ),
    );
    _sellingController.text = _numberInputText(
      _asDouble(
        _firstExistingValue(product, const [
          'selling_price',
          'price',
          'retail_price',
        ]),
      ),
    );
    _wholesaleController.text = _numberInputText(
      _asDouble(
        _firstExistingValue(product, const [
          'wholesale_price',
          'wholesale_cost',
        ]),
      ),
    );
    _discountController.text = _numberInputText(
      _asDouble(
        _firstExistingValue(product, const ['discount_percent', 'discount']),
      ),
    );
    final unit = _valueText(product, const ['measurement_unit', 'unit']);
    if (_units.contains(unit)) _unit = unit;
    final discountType = _valueText(product, const ['discount_type']);
    if (_discountTypes.contains(discountType)) _discountType = discountType;
    final ntin = _valueText(product, const ['ntin_code']);
    _ntinCode = ntin.isEmpty ? null : ntin;
  }

  @override
  void dispose() {
    _barcodeSearchDebounce?.cancel();
    _nameController.dispose();
    _barcodeController.dispose();
    _localBarcodeController.dispose();
    _conversionController.dispose();
    _arrivalController.dispose();
    _markupController.dispose();
    _sellingController.dispose();
    _wholesaleController.dispose();
    _discountController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/categories',
        query: {'organization_id': widget.organizationId, 'perPage': 100},
      );
      if (!mounted) {
        return;
      }
      final categories = _dataList(response);
      final productCategoryId =
          widget.product == null
              ? null
              : _entityId(widget.product!, const ['category_id']) ??
                  _nestedEntityId(widget.product!['category']);
      Map<String, dynamic>? selectedCategory;
      for (final category in categories) {
        if (_entityId(category, const ['id']) == productCategoryId) {
          selectedCategory = category;
          break;
        }
      }
      setState(() {
        _categories = categories;
        _category = selectedCategory;
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить категории: $error');
    }
  }

  Future<void> _generateBarcode({String? token, bool showErrors = true}) async {
    setState(() => _isGeneratingBarcode = true);
    try {
      final authToken = token ?? await _requireToken();
      final response = await _getMap(
        token: authToken,
        path: '/api/director/products/generate-barcode',
        query: {'organization_id': widget.organizationId},
      );
      if (!mounted) {
        return;
      }
      final barcode = _formatPlain(_responseData(response)['barcode']);
      setState(() {
        if (barcode != '0') {
          _barcodeController.text = barcode;
          _barcodeSearchMessage = null;
          _ntinCode = null;
          _barcodeSearchRequest++;
        }
        _isGeneratingBarcode = false;
      });
    } on AppException catch (exception) {
      if (!mounted) {
        return;
      }
      setState(() => _isGeneratingBarcode = false);
      if (showErrors) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _isGeneratingBarcode = false);
      if (showErrors) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сгенерировать штрихкод: $error')),
        );
      }
    }
  }

  void _onBarcodeChanged(String value) {
    _barcodeSearchDebounce?.cancel();
    _barcodeSearchRequest++;
    _ntinCode = null;

    final search = value.trim();
    if (search.isEmpty) {
      if (_isSearchingBarcode || _barcodeSearchMessage != null) {
        setState(() {
          _isSearchingBarcode = false;
          _barcodeSearchMessage = null;
        });
      }
      return;
    }

    if (!isSupportedProductBarcode(search)) {
      setState(() {
        _isSearchingBarcode = false;
        _barcodeSearchMessage = null;
      });
      return;
    }

    _barcodeSearchDebounce = Timer(
      const Duration(milliseconds: 550),
      () => _searchProductByBarcode(search),
    );
  }

  Future<void> _searchProductByBarcode(String search) async {
    final request = ++_barcodeSearchRequest;
    setState(() {
      _isSearchingBarcode = true;
      _barcodeSearchMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/products/global-search',
        query: {'search': search},
      );
      if (!mounted || request != _barcodeSearchRequest) {
        return;
      }

      final results = _dataList(response);
      if (results.isEmpty) {
        setState(() {
          _isSearchingBarcode = false;
          _barcodeSearchMessage = 'Товар не найден в глобальной базе и НКТ';
          _ntinCode = null;
        });
        return;
      }

      final product = results.first;
      final name = _formatPlain(
        _firstExistingValue(product, const ['name', 'product_name', 'title']),
      );
      final barcode = _formatPlain(
        _firstExistingValue(product, const ['barcode', 'bar_code']),
      );
      final unit = _formatPlain(
        _firstExistingValue(product, const ['measurement_unit', 'unit']),
      );
      final ntinCode = _formatPlain(product['ntin_code']);
      final source = _formatPlain(product['source']);

      setState(() {
        if (name != '0') {
          _nameController.text = name;
        }
        if (barcode != '0' && barcode != _barcodeController.text.trim()) {
          _barcodeController.text = barcode;
        }
        if (unit != '0') {
          _unit = _units.contains(unit) ? unit : _unit;
        }
        _ntinCode = ntinCode == '0' ? null : ntinCode;
        _isSearchingBarcode = false;
        _barcodeSearchMessage =
            source == 'national_catalog'
                ? 'Данные заполнены из НКТ'
                : 'Данные заполнены из глобальной базы';
      });
    } on AppException catch (exception) {
      if (!mounted || request != _barcodeSearchRequest) {
        return;
      }
      setState(() {
        _isSearchingBarcode = false;
        _barcodeSearchMessage = exception.message;
      });
    } catch (error) {
      if (!mounted || request != _barcodeSearchRequest) {
        return;
      }
      setState(() {
        _isSearchingBarcode = false;
        _barcodeSearchMessage = 'Не удалось найти товар: $error';
      });
    }
  }

  Future<String> _requireToken() async {
    final token = await _authLocalDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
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
        options: Options(headers: _headers(token)),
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
        options: Options(headers: _headers(token)),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Future<Map<String, dynamic>> _postMultipart({
    required String token,
    required String path,
    required FormData data,
  }) async {
    try {
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Future<Map<String, dynamic>> _putMultipart({
    required String token,
    required String path,
    required FormData data,
  }) async {
    try {
      final response = await _apiClient.dio.put<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ),
      );
      return response.data ?? const {};
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Map<String, String> _headers(String token) {
    return {
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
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

  Future<void> _createCategory() async {
    final result = await showModalBottomSheet<_CategoryDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (_) => const _CategoryCreateSheet(),
    );
    if (result == null) {
      return;
    }

    try {
      final token = await _requireToken();
      final response = await _postMap(
        token: token,
        path: '/api/director/categories',
        data: {
          'organization_id': widget.organizationId,
          'name': result.name,
          if (result.markup > 0) 'markup': result.markup,
        },
      );
      if (!mounted) {
        return;
      }
      final category = _responseData(response);
      setState(() {
        _categories = [..._categories, category];
        _category = category;
      });
    } on AppException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать категорию: $error')),
        );
      }
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final barcode = _barcodeController.text.trim();
    final categoryId =
        _category == null ? null : _entityId(_category!, const ['id']);
    final arrivalCost = _asDouble(_arrivalController.text.replaceAll(',', '.'));
    final sellingPrice = _asDouble(
      _sellingController.text.replaceAll(',', '.'),
    );
    final discountPercent = _asDouble(
      _discountController.text.replaceAll(',', '.'),
    );
    if (name.isEmpty ||
        barcode.isEmpty ||
        !isSupportedProductBarcode(barcode) ||
        categoryId == null ||
        arrivalCost < 0 ||
        sellingPrice < 0 ||
        discountPercent < 0 ||
        discountPercent > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Заполните название, штрихкод от 6 до 14 цифр, категорию, цены, наценку и скидку',
          ),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final token = await _requireToken();
      final formData = FormData.fromMap({
        'organization_id': widget.organizationId,
        'name': name,
        'barcode': barcode,
        'measurement_unit': _unit,
        if (_ntinCode != null && _ntinCode!.isNotEmpty) 'ntin_code': _ntinCode,
        if (_unit != 'шт.' && _conversionController.text.trim().isNotEmpty)
          'conversion_value': _asDouble(
            _conversionController.text.replaceAll(',', '.'),
          ),
        'category_id': categoryId,
        'arrival_cost': arrivalCost,
        'selling_price': sellingPrice,
        if (_localBarcodeController.text.trim().isNotEmpty)
          'local_barcode': _localBarcodeController.text.trim(),
        if (_wholesaleController.text.trim().isNotEmpty)
          'wholesale_price': _asDouble(
            _wholesaleController.text.replaceAll(',', '.'),
          ),
        'discount_type': _discountType,
        'discount_percent': discountPercent,
        if (_cover != null)
          'cover': await MultipartFile.fromFile(
            _cover!.path,
            filename: _cover!.name,
          ),
      });
      final productId =
          widget.product == null
              ? null
              : _entityId(widget.product!, const ['id', 'product_id']);
      if (_isEditing && productId == null) {
        throw const AppException(message: 'Не удалось определить товар');
      }
      final response =
          _isEditing
              ? await _putMultipart(
                token: token,
                path: '/api/director/products/$productId',
                data: formData,
              )
              : await _postMultipart(
                token: token,
                path: '/api/director/products',
                data: formData,
              );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(_responseData(response));
    } on AppException catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(exception.message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось ${_isEditing ? 'сохранить' : 'создать'} товар: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _recalculateSellingPrice(String _) {
    final arrivalText = _arrivalController.text.trim();
    final markupText = _markupController.text.trim();
    if (arrivalText.isEmpty || markupText.isEmpty) {
      return;
    }

    final arrivalCost = double.tryParse(arrivalText.replaceAll(',', '.'));
    final markupPercent = double.tryParse(markupText.replaceAll(',', '.'));
    if (arrivalCost == null ||
        markupPercent == null ||
        arrivalCost < 0 ||
        markupPercent < -100) {
      return;
    }

    final sellingPrice = arrivalCost * (1 + markupPercent / 100);
    _sellingController.text = _numberInputText(sellingPrice);
  }

  void _recalculateMarkup(String _) {
    final arrivalText = _arrivalController.text.trim();
    final sellingText = _sellingController.text.trim();
    if (arrivalText.isEmpty || sellingText.isEmpty) {
      return;
    }

    final arrivalCost = double.tryParse(arrivalText.replaceAll(',', '.'));
    final sellingPrice = double.tryParse(sellingText.replaceAll(',', '.'));
    if (arrivalCost == null ||
        sellingPrice == null ||
        arrivalCost <= 0 ||
        sellingPrice < 0) {
      return;
    }

    final markupPercent = (sellingPrice / arrivalCost - 1) * 100;
    _markupController.text = _numberInputText(markupPercent);
  }

  Future<void> _pickCover() async {
    final image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (image == null || !mounted) {
      return;
    }
    setState(() => _cover = image);
  }

  Future<void> _openBarcodeScanner() async {
    final barcode = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const BarcodeScannerPage()),
    );
    if (barcode == null || !mounted) {
      return;
    }

    _barcodeController.text = barcode;
    _onBarcodeChanged(barcode);
  }

  String _discountTypeLabel(String type) {
    switch (type) {
      case 'fixed':
        return 'Фиксированная';
      case 'forbidden':
        return 'Запрещена';
      case 'automatic':
      default:
        return 'Автоматическая';
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _SupplyAppBar(
          title: _isEditing ? 'Редактирование товара' : 'Новый товар',
        ),
        body: SafeArea(
          top: false,
          child:
              _isLoading
                  ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF173729)),
                  )
                  : _errorMessage != null
                  ? _SupplyError(
                    message: _errorMessage!,
                    onRetry: _loadCategories,
                  )
                  : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _ProductCoverPicker(
                        cover: _cover,
                        onPick: _pickCover,
                        onRemove: () => setState(() => _cover = null),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _nameController,
                        decoration: _supplyInputDecoration('Название товара'),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _barcodeController,
                              onChanged: _onBarcodeChanged,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(
                                  maxProductBarcodeLength,
                                ),
                              ],
                              decoration: _supplyInputDecoration('Штрихкод'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: _openBarcodeScanner,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF1E88E5),
                                side: const BorderSide(
                                  color: Color(0xFF1E88E5),
                                  width: 1.2,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: SvgPicture.asset(
                                'assets/icons/scanner.svg',
                                width: 22,
                                height: 22,
                                colorFilter: const ColorFilter.mode(
                                  Color(0xFF1E88E5),
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed:
                                  _isGeneratingBarcode
                                      ? null
                                      : () => _generateBarcode(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF1E88E5),
                                side: const BorderSide(
                                  color: Color(0xFF1E88E5),
                                  width: 1.2,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child:
                                  _isGeneratingBarcode
                                      ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFF1E88E5),
                                        ),
                                      )
                                      : const Icon(Icons.refresh_rounded),
                            ),
                          ),
                        ],
                      ),
                      if (_isSearchingBarcode ||
                          _barcodeSearchMessage != null) ...[
                        const SizedBox(height: 8),
                        _ProductLookupStatus(
                          isLoading: _isSearchingBarcode,
                          message: _barcodeSearchMessage,
                        ),
                      ],
                      const SizedBox(height: 14),
                      TextField(
                        controller: _localBarcodeController,
                        decoration: _supplyInputDecoration(
                          'Локальный штрихкод',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _SupplyDropdown<Map<String, dynamic>>(
                              label: 'Категория',
                              hintText: 'Выберите категорию',
                              value:
                                  _categories.contains(_category)
                                      ? _category
                                      : null,
                              items: _categories,
                              itemLabel:
                                  (category) =>
                                      _displayValue(category, const ['name']),
                              onChanged:
                                  (category) =>
                                      setState(() => _category = category),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: _createCategory,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF1E88E5),
                                side: const BorderSide(
                                  color: Color(0xFF1E88E5),
                                  width: 1.2,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              child: const Icon(Icons.add_rounded),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _SupplyDropdown<String>(
                        label: 'Единица',
                        value: _unit,
                        items: _units,
                        itemLabel: (unit) => unit,
                        onChanged:
                            (unit) => setState(() => _unit = unit ?? 'шт.'),
                      ),
                      if (_unit != 'шт.') ...[
                        const SizedBox(height: 14),
                        TextField(
                          controller: _conversionController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: _supplyInputDecoration('Коэффициент'),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _arrivalController,
                              onChanged: _recalculateSellingPrice,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _supplyInputDecoration(
                                'Закуп',
                                suffixText: '₸',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _markupController,
                              onChanged: _recalculateSellingPrice,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              decoration: _supplyInputDecoration(
                                'Наценка',
                                suffixText: '%',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _sellingController,
                        onChanged: _recalculateMarkup,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: _supplyInputDecoration(
                          'Продажная цена',
                          suffixText: '₸',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _wholesaleController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: _supplyInputDecoration(
                          'Оптовая цена',
                          suffixText: '₸',
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _SupplyDropdown<String>(
                              label: 'Тип скидки',
                              value: _discountType,
                              items: _discountTypes,
                              itemLabel: _discountTypeLabel,
                              onChanged:
                                  (type) => setState(
                                    () => _discountType = type ?? 'automatic',
                                  ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _discountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: _supplyInputDecoration('Скидка, %'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 50,
                        child: FilledButton(
                          onPressed: _isSubmitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color.fromARGB(255, 0, 0, 0),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child:
                              _isSubmitting
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                  : Text(
                                    _isEditing ? 'Сохранить' : 'Создать товар',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }
}

class _CategoryDraft {
  const _CategoryDraft({required this.name, required this.markup});

  final String name;
  final double markup;
}

class _ProductLookupStatus extends StatelessWidget {
  const _ProductLookupStatus({required this.isLoading, required this.message});

  final bool isLoading;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = isLoading ? 'Поиск товара...' : message ?? '';
    final isError =
        !isLoading &&
        (text.startsWith('Не удалось') ||
            text.startsWith('Товар не найден') ||
            text.startsWith('Сессия истекла'));
    final color = isError ? const Color(0xFFD93025) : const Color(0xFF1E8E3E);

    return Row(
      children: [
        if (isLoading) ...[
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFF1E88E5),
            ),
          ),
          const SizedBox(width: 8),
        ] else ...[
          Icon(
            isError ? Icons.info_outline_rounded : Icons.check_circle_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _ProductCoverPicker extends StatelessWidget {
  const _ProductCoverPicker({
    required this.cover,
    required this.onPick,
    required this.onRemove,
  });

  final XFile? cover;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 156,
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE5E5E5)),
        ),
        clipBehavior: Clip.antiAlias,
        child:
            cover == null
                ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.add_a_photo_outlined,
                      color: Color(0xFF1E88E5),
                      size: 30,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Добавить фото',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF1E88E5),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                )
                : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(File(cover!.path), fit: BoxFit.cover),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: onRemove,
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
      ),
    );
  }
}

class _CategoryCreateSheet extends StatefulWidget {
  const _CategoryCreateSheet();

  @override
  State<_CategoryCreateSheet> createState() => _CategoryCreateSheetState();
}

class _CategoryCreateSheetState extends State<_CategoryCreateSheet> {
  final _nameController = TextEditingController();
  final _markupController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _markupController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      return;
    }
    Navigator.of(context).pop(
      _CategoryDraft(
        name: name,
        markup: _asDouble(_markupController.text.replaceAll(',', '.')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, bottomInset + 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Новая категория',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _nameController,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  decoration: _supplyInputDecoration('Название'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _markupController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: _supplyInputDecoration('Наценка, %'),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF66766D),
                            side: const BorderSide(color: Color(0xFFE5E5E5)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: const Text(
                            'Отмена',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF173729),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          child: const Text(
                            'Создать',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SupplyDocumentCard extends StatelessWidget {
  const _SupplyDocumentCard({
    required this.dateText,
    required this.organizationName,
    required this.store,
    required this.stores,
    required this.storeLocked,
    required this.warehouse,
    required this.warehouses,
    required this.supplier,
    required this.suppliers,
    required this.noteController,
    required this.isCreditPurchase,
    required this.onDateTap,
    required this.onStoreChanged,
    required this.onWarehouseChanged,
    required this.onSupplierChanged,
    required this.onCreditChanged,
  });

  final String dateText;
  final String organizationName;
  final DirectorStore? store;
  final List<DirectorStore> stores;
  final bool storeLocked;
  final Map<String, dynamic>? warehouse;
  final List<Map<String, dynamic>> warehouses;
  final Map<String, dynamic>? supplier;
  final List<Map<String, dynamic>> suppliers;
  final TextEditingController noteController;
  final bool isCreditPurchase;
  final VoidCallback onDateTap;
  final ValueChanged<DirectorStore?> onStoreChanged;
  final ValueChanged<Map<String, dynamic>?> onWarehouseChanged;
  final ValueChanged<Map<String, dynamic>?> onSupplierChanged;
  final ValueChanged<bool> onCreditChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Документ',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const _SupplyTinyBadge(
                text: 'Черновик',
                color: Color(0xFF66766D),
              ),
            ],
          ),
          const SizedBox(height: 12),
          BlueFilterButton(
            label: dateText,
            icon: Icons.event_rounded,
            onTap: onDateTap,
          ),
          const SizedBox(height: 15),
          _SupplyReadOnlyField(label: 'Организация', value: organizationName),
          const SizedBox(height: 15),
          if (storeLocked)
            _SupplyReadOnlyField(label: 'Магазин', value: store?.name ?? '')
          else
            _SupplyDropdown<DirectorStore>(
              label: 'Магазин',
              value: store,
              items: stores,
              itemLabel: (store) => store.name,
              onChanged: onStoreChanged,
            ),
          const SizedBox(height: 15),
          _SupplyDropdown<Map<String, dynamic>>(
            label: 'Склад',
            value: warehouses.contains(warehouse) ? warehouse : null,
            items: warehouses,
            itemLabel: (warehouse) => _displayValue(warehouse, const ['name']),
            onChanged: onWarehouseChanged,
          ),
          const SizedBox(height: 15),
          _SupplyDropdown<Map<String, dynamic>>(
            label: 'Поставщик',
            value: suppliers.contains(supplier) ? supplier : null,
            items: suppliers,
            itemLabel: (supplier) => _displayValue(supplier, const ['name']),
            onChanged: onSupplierChanged,
          ),
          const SizedBox(height: 15),
          SwitchListTile.adaptive(
            value: isCreditPurchase,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Закупка в долг',
              style: TextStyle(
                color: Color(0xFF202124),
                fontWeight: FontWeight.w700,
              ),
            ),
            activeThumbColor: const Color(0xFF173729),
            onChanged: onCreditChanged,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: noteController,
            minLines: 2,
            maxLines: 3,
            decoration: _supplyInputDecoration('Комментарий'),
          ),
        ],
      ),
    );
  }
}

class _SupplyAddProductButton extends StatelessWidget {
  const _SupplyAddProductButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFEAF2FF),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFB8D7FF)),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E88E5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Добавить товар',
                  style: TextStyle(
                    color: Color(0xFF202124),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF1E88E5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SupplySearchField extends StatelessWidget {
  const _SupplySearchField({
    required this.controller,
    required this.isLoading,
    required this.onChanged,
    required this.onScan,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool isLoading;
  final ValueChanged<String> onChanged;
  final VoidCallback onScan;
  final VoidCallback onSubmitted;
  final VoidCallback onClear;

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
            onChanged: onChanged,
            onSubmitted: (_) => onSubmitted(),
            decoration: InputDecoration(
              hintText: 'Добавить товар',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFF1E88E5),
                size: 21,
              ),
              suffixIcon: SizedBox(
                width: 96,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isLoading)
                      const Padding(
                        padding: EdgeInsets.only(right: 14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF1E88E5),
                          ),
                        ),
                      )
                    else if (value.text.isNotEmpty)
                      IconButton(
                        onPressed: onClear,
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF1E88E5),
                          size: 20,
                        ),
                      ),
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

class _SupplySearchResults extends StatelessWidget {
  const _SupplySearchResults({
    required this.items,
    required this.selectedProductIds,
    required this.onAdd,
  });

  final List<Map<String, dynamic>> items;
  final Set<String> selectedProductIds;
  final ValueChanged<Map<String, dynamic>> onAdd;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xFFFAFAFA)),
      child: Column(
        children: [
          for (final item in items)
            Builder(
              builder: (context) {
                final productId = _entityId(item, const ['id', 'product_id']);
                final isSelected =
                    productId != null && selectedProductIds.contains(productId);

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onAdd(item),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: Color(0xFFE5E5E5)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: _SupplyProductTitle(item: item)),
                          if (isSelected)
                            const Padding(
                              padding: EdgeInsets.only(left: 10, right: 4),
                              child: Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF1E8E3E),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _SupplyItemsList extends StatelessWidget {
  const _SupplyItemsList({
    required this.items,
    required this.totalAmount,
    required this.onRemove,
    required this.onChanged,
  });

  final List<_SupplyItemDraft> items;
  final double totalAmount;
  final ValueChanged<_SupplyItemDraft> onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
    );
    if (items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Товары', style: titleStyle),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Добавьте товары через поиск',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF66766D)),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Товары', style: titleStyle)),
            Text(
              _formatMoney(totalAmount),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xFF202124),
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final item in items) ...[
          _SupplyItemCard(
            item: item,
            onRemove: () => onRemove(item),
            onChanged: onChanged,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SupplyItemCard extends StatelessWidget {
  const _SupplyItemCard({
    required this.item,
    required this.onRemove,
    required this.onChanged,
  });

  final _SupplyItemDraft item;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _SupplyProductTitle(item: item.source)),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: Color(0xFFE53935),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.quantityController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => onChanged(),
                  decoration: _supplyInputDecoration('Кол-во'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: item.arrivalPriceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => onChanged(),
                  decoration: _supplyInputDecoration('Закуп'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: item.priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => onChanged(),
                  decoration: _supplyInputDecoration('Продажа'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Сумма: ${_formatMoney(item.quantity * item.arrivalPrice)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF202124),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SupplyPaymentCard extends StatelessWidget {
  const _SupplyPaymentCard({
    required this.enabled,
    required this.disabled,
    required this.accounts,
    required this.payments,
    required this.totalAmount,
    required this.paymentsTotal,
    required this.remainingAmount,
    required this.onEnabledChanged,
    required this.onAddPayment,
    required this.onRemovePayment,
    required this.onChanged,
  });

  final bool enabled;
  final bool disabled;
  final List<Map<String, dynamic>> accounts;
  final List<_SupplyPaymentDraft> payments;
  final double totalAmount;
  final double paymentsTotal;
  final double remainingAmount;
  final ValueChanged<bool> onEnabledChanged;
  final VoidCallback onAddPayment;
  final ValueChanged<_SupplyPaymentDraft> onRemovePayment;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            value: enabled,
            contentPadding: EdgeInsets.zero,
            title: Text(
              disabled ? 'Платежи недоступна для закупки в долг' : 'Платежи',
              style: const TextStyle(
                color: Color(0xFF202124),
                fontWeight: FontWeight.w800,
              ),
            ),
            activeThumbColor: const Color(0xFF173729),
            onChanged: disabled ? null : onEnabledChanged,
          ),
          if (enabled && !disabled) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _SupplyPaymentMetric(
                    label: 'Оплата',
                    value: _formatMoney(paymentsTotal),
                    isWarning: paymentsTotal > totalAmount,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SupplyPaymentMetric(
                    label: 'Остаток',
                    value: _formatMoney(remainingAmount),
                  ),
                ),
              ],
            ),
            if (paymentsTotal > totalAmount) ...[
              const SizedBox(height: 10),
              Text(
                'Сумма оплат не может быть больше суммы товаров',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFFD93025),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 12),
            for (final payment in payments) ...[
              _SupplyPaymentItem(
                payment: payment,
                accounts: accounts,
                maxAmount: (totalAmount - (paymentsTotal - payment.amount))
                    .clamp(0, double.infinity),
                canRemove: payments.length > 1,
                onRemove: () => onRemovePayment(payment),
                onChanged: onChanged,
              ),
              const SizedBox(height: 10),
            ],
            if (remainingAmount > 0) ...[
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: onAddPayment,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1E88E5),
                    side: const BorderSide(
                      color: Color(0xFF1E88E5),
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(
                    'Добавить платеж (${_formatMoney(remainingAmount)})',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SupplyPaymentItem extends StatelessWidget {
  const _SupplyPaymentItem({
    required this.payment,
    required this.accounts,
    required this.maxAmount,
    required this.canRemove,
    required this.onRemove,
    required this.onChanged,
  });

  final _SupplyPaymentDraft payment;
  final List<Map<String, dynamic>> accounts;
  final double maxAmount;
  final bool canRemove;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _SupplyDropdown<Map<String, dynamic>>(
                  label: 'Счет',
                  value:
                      accounts.contains(payment.account)
                          ? payment.account
                          : null,
                  items: accounts,
                  itemLabel:
                      (account) => _displayValue(account, const ['name']),
                  onChanged: (account) {
                    payment.account = account;
                    onChanged();
                  },
                ),
              ),
              if (canRemove) ...[
                const SizedBox(width: 6),
                IconButton(
                  onPressed: onRemove,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFE53935),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: payment.amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) {
              if (payment.amount > maxAmount) {
                final text = _numberInputText(maxAmount);
                payment.amountController.value = TextEditingValue(
                  text: text,
                  selection: TextSelection.collapsed(offset: text.length),
                );
              }
              onChanged();
            },
            decoration: _supplyInputDecoration('Сумма'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: payment.commentController,
            minLines: 2,
            maxLines: 3,
            decoration: _supplyInputDecoration('Комментарий оплаты'),
          ),
        ],
      ),
    );
  }
}

class _SupplyPaymentMetric extends StatelessWidget {
  const _SupplyPaymentMetric({
    required this.label,
    required this.value,
    this.isWarning = false,
  });

  final String label;
  final String value;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final color = isWarning ? const Color(0xFFD93025) : const Color(0xFF202124);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: const Color(0xFF66766D)),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }
}

class _SupplyActions extends StatelessWidget {
  const _SupplyActions({
    required this.isDraftLoading,
    required this.isCompleteLoading,
    required this.canComplete,
    required this.onSaveDraft,
    required this.onComplete,
  });

  final bool isDraftLoading;
  final bool isCompleteLoading;
  final bool canComplete;
  final VoidCallback onSaveDraft;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    final anyLoading = isDraftLoading || isCompleteLoading;
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 50,
            child: OutlinedButton(
              onPressed: anyLoading ? null : onSaveDraft,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF1E88E5),
                side: const BorderSide(color: Color(0xFF1E88E5), width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child:
                  isDraftLoading
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF1E88E5),
                        ),
                      )
                      : const Text(
                        'Сохранить черновик',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: anyLoading || !canComplete ? null : onComplete,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF173729),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child:
                  isCompleteLoading
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Text(
                        'Завершить',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SupplyItemDraft {
  _SupplyItemDraft({
    required this.productId,
    required this.source,
    required double quantity,
    required double arrivalPrice,
    required double price,
  }) : quantityController = TextEditingController(
         text: _numberInputText(quantity),
       ),
       arrivalPriceController = TextEditingController(
         text: _numberInputText(arrivalPrice),
       ),
       priceController = TextEditingController(text: _numberInputText(price));

  factory _SupplyItemDraft.fromProduct(Map<String, dynamic> product) {
    return _SupplyItemDraft(
      productId: _entityId(product, const ['id', 'product_id']) ?? '',
      source: product,
      quantity: 1,
      arrivalPrice: _asDouble(
        _firstExistingValue(product, const ['arrival_cost', 'arrival_price']),
      ),
      price: _asDouble(
        _firstExistingValue(product, const ['selling_price', 'price']),
      ),
    );
  }

  factory _SupplyItemDraft.fromSupplyItem(Map<String, dynamic> item) {
    final product = _responseMap(item, 'product');
    final source = product.isEmpty ? item : product;
    return _SupplyItemDraft(
      productId:
          _entityId(item, const ['product_id']) ??
          _entityId(product, const ['id', 'product_id']) ??
          '',
      source: source,
      quantity: _asDouble(_firstExistingValue(item, const ['quantity', 'qty'])),
      arrivalPrice: _asDouble(
        _firstExistingValue(item, const [
          'arrival_price',
          'arrival_cost',
          'purchase_price',
        ]),
      ),
      price: _asDouble(
        _firstExistingValue(item, const [
          'price',
          'selling_price',
          'sale_price',
        ]),
      ),
    );
  }

  final String productId;
  final Map<String, dynamic> source;
  final TextEditingController quantityController;
  final TextEditingController arrivalPriceController;
  final TextEditingController priceController;

  double get quantity =>
      _asDouble(quantityController.text.replaceAll(',', '.'));
  double get arrivalPrice =>
      _asDouble(arrivalPriceController.text.replaceAll(',', '.'));
  double get price => _asDouble(priceController.text.replaceAll(',', '.'));

  Map<String, dynamic> toJson() {
    return {
      'product_id': productId,
      'quantity': quantity,
      'arrival_price': arrivalPrice,
      'price': price,
    };
  }

  void dispose() {
    quantityController.dispose();
    arrivalPriceController.dispose();
    priceController.dispose();
  }
}

class _SupplyPaymentDraft {
  _SupplyPaymentDraft({required this.account, required double amount})
    : amountController = TextEditingController(text: _numberInputText(amount)),
      commentController = TextEditingController(text: 'Оплата приемки');

  Map<String, dynamic>? account;
  final TextEditingController amountController;
  final TextEditingController commentController;

  double get amount => _asDouble(amountController.text.replaceAll(',', '.'));

  void dispose() {
    amountController.dispose();
    commentController.dispose();
  }
}

class _SupplyReadOnlyField extends StatelessWidget {
  const _SupplyReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: _supplyInputDecoration(label),
      child: Text(
        value.isEmpty ? 'Не выбран' : value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: const Color(0xFF202124),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _SupplyDropdown<T> extends StatelessWidget {
  const _SupplyDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    this.hintText,
  });

  final String label;
  final T? value;
  final List<T> items;
  final String Function(T item) itemLabel;
  final ValueChanged<T?> onChanged;
  final String? hintText;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      menuMaxHeight: 320,
      itemHeight: 56,
      hint:
          hintText == null
              ? null
              : Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  hintText!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: const Color(0xFF66766D),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
      disabledHint: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          items.isEmpty ? 'Список пуст' : hintText ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: const Color(0xFF66766D),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      selectedItemBuilder:
          (_) =>
              items
                  .map(
                    (item) => Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        itemLabel(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: const Color(0xFF202124),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                  .toList(),
      items:
          items
              .map(
                (item) => DropdownMenuItem<T>(
                  value: item,
                  child: Text(
                    itemLabel(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: const Color(0xFF202124),
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
              )
              .toList(),
      onChanged: items.isEmpty ? null : onChanged,
      decoration: _supplyInputDecoration(label),
    );
  }
}

class _SupplyProductTitle extends StatelessWidget {
  const _SupplyProductTitle({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _displayValue(item, const ['name', 'product_name', 'title']),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: const Color(0xFF202124),
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _formatPlain(
            _firstExistingValue(item, const ['barcode', 'local_barcode']),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: const Color(0xFF66766D)),
        ),
      ],
    );
  }
}

class _SupplyDetailHeader extends StatelessWidget {
  const _SupplyDetailHeader({
    required this.date,
    required this.supplier,
    required this.warehouse,
    required this.note,
    required this.completed,
    required this.isCreditPurchase,
    required this.onEdit,
  });

  final String date;
  final String supplier;
  final String warehouse;
  final String note;
  final bool completed;
  final bool isCreditPurchase;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _SupplyTinyBadge(
                      text: completed ? 'Завершена' : 'Черновик',
                      color:
                          completed
                              ? const Color(0xFF1E8E3E)
                              : const Color(0xFF66766D),
                    ),
                    if (isCreditPurchase)
                      const _SupplyTinyBadge(
                        text: 'В долг',
                        color: Color(0xFFD93025),
                      ),
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFEAF2FF),
                    foregroundColor: const Color(0xFF1E88E5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _SupplyDetailRow(label: 'Дата', value: date),
          _SupplyDetailRow(label: 'Поставщик', value: supplier),
          _SupplyDetailRow(label: 'Склад', value: warehouse),
          if (note != '0') _SupplyDetailRow(label: 'Комментарий', value: note),
        ],
      ),
    );
  }
}

class _SupplyDetailTotals extends StatelessWidget {
  const _SupplyDetailTotals({required this.supply});

  final Map<String, dynamic> supply;

  @override
  Widget build(BuildContext context) {
    final values = [
      (
        'Товары',
        _formatMoney(
          _firstExistingValue(supply, const [
            'products_total_arrival',
            'amount_arrival',
            'total_arrival',
          ]),
        ),
      ),
      ('Оплачено', _formatMoney(supply['payments_total'])),
      ('Остаток', _formatMoney(supply['document_unpaid_amount'])),
      ('Позиций', _formatPlain(supply['items_count'])),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in values)
          SizedBox(
            width: (MediaQuery.sizeOf(context).width - 40) / 2,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE5E5E5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value.$1,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF66766D),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    value.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF202124),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SupplyDetailItems extends StatelessWidget {
  const _SupplyDetailItems({required this.items});

  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    return _SupplyDetailSection(
      title: 'Товары',
      emptyText: 'Товары не указаны',
      children: [
        for (final item in items)
          _SupplyDetailLineCard(
            title: _displayValue(item, const ['name', 'product_name']),
            subtitle: _formatPlain(
              _firstExistingValue(item, const ['barcode', 'local_barcode']),
            ),
            rows: [
              ('Кол-во', _formatQuantity(_asDouble(item['quantity']))),
              ('Закуп', _formatMoney(item['arrival_price'])),
              ('Продажа', _formatMoney(item['price'])),
            ],
          ),
      ],
    );
  }
}

class _SupplyDetailPayments extends StatelessWidget {
  const _SupplyDetailPayments({
    required this.payments,
    required this.unpaidAmount,
    required this.onAddPayment,
  });

  final List<Map<String, dynamic>> payments;
  final double unpaidAmount;
  final VoidCallback? onAddPayment;

  @override
  Widget build(BuildContext context) {
    return _SupplyDetailSection(
      title: 'Оплаты',
      emptyText: 'Оплат пока нет',
      trailing: _SupplyTinyBadge(
        text:
            unpaidAmount > 0
                ? 'Остаток ${_formatMoney(unpaidAmount)}'
                : 'Оплачена',
        color:
            unpaidAmount > 0
                ? const Color(0xFFD93025)
                : const Color(0xFF1E8E3E),
      ),
      children: [
        if (onAddPayment != null)
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              onPressed: onAddPayment,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF173729),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              icon: const Icon(Icons.add_card_outlined),
              label: const Text(
                'Добавить платеж',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        for (final payment in payments)
          _SupplyDetailLineCard(
            title: _formatMoney(payment['amount']),
            subtitle: _formatPlain(payment['comment']),
            rows: [
              (
                'Счет',
                _formatPlain(payment['account_name'] ?? payment['account_id']),
              ),
              ('Номер', _formatPlain(payment['number'])),
            ],
          ),
      ],
    );
  }
}

class _SupplyDetailSection extends StatelessWidget {
  const _SupplyDetailSection({
    required this.title,
    required this.emptyText,
    required this.children,
    this.trailing,
  });

  final String title;
  final String emptyText;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: titleStyle)),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 10),
        if (children.isEmpty)
          _SupplyEmptyCard(text: emptyText)
        else
          for (final child in children) ...[child, const SizedBox(height: 10)],
      ],
    );
  }
}

class _SupplyDetailLineCard extends StatelessWidget {
  const _SupplyDetailLineCard({
    required this.title,
    required this.subtitle,
    required this.rows,
  });

  final String title;
  final String subtitle;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: const Color(0xFF202124),
              fontWeight: FontWeight.w800,
            ),
          ),
          if (subtitle != '0') ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: const Color(0xFF66766D)),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final row in rows)
                _SupplyDetailMetric(label: row.$1, value: row.$2),
            ],
          ),
        ],
      ),
    );
  }
}

class _SupplyDetailMetric extends StatelessWidget {
  const _SupplyDetailMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: const Color(0xFF66766D)),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF202124),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SupplyDetailRow extends StatelessWidget {
  const _SupplyDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF66766D),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF202124),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SupplyListCard extends StatelessWidget {
  const _SupplyListCard({
    required this.title,
    required this.date,
    required this.subtitle,
    required this.completed,
    required this.itemsCount,
    required this.amount,
    required this.unpaidAmount,
    required this.onTap,
  });

  final String title;
  final String date;
  final String subtitle;
  final bool completed;
  final int itemsCount;
  final dynamic amount;
  final double unpaidAmount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final statusColor =
        completed ? const Color(0xFF1E8E3E) : const Color(0xFF66766D);
    final paymentColor =
        unpaidAmount > 0 ? const Color(0xFFD93025) : const Color(0xFF1E8E3E);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE5E5E5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF173729).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                Icons.move_to_inbox_outlined,
                color: Color(0xFF173729),
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF202124),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF66766D),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        date,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: const Color(0xFF66766D),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _SupplyTinyBadge(
                        text: completed ? 'Завершена' : 'Черновик',
                        color: statusColor,
                      ),
                      _SupplyTinyBadge(
                        text:
                            unpaidAmount > 0
                                ? 'Не оплачена полностью'
                                : 'Оплачена полностью',
                        color: paymentColor,
                      ),
                      _SupplyTinyBadge(
                        text: '$itemsCount поз.',
                        color: const Color(0xFF66766D),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Сумма: ${_formatMoney(amount)}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF202124),
                      fontWeight: FontWeight.w800,
                    ),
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

class _SupplySummaryGrid extends StatelessWidget {
  const _SupplySummaryGrid({required this.summary});

  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    final values = [
      ('Всего', _formatPlain(summary['total_count'])),
      ('Завершены', _formatPlain(summary['completed_count'])),
      // ('Черновики', _formatPlain(summary['draft_count'])),
      ('Сумма', _formatMoney(summary['total_arrival_amount'])),
      ('Остаток', _formatMoney(summary['total_unpaid_amount'])),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in values)
          SizedBox(
            width: (MediaQuery.sizeOf(context).width - 40) / 2,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE5E5E5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value.$1,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF66766D),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    value.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: const Color(0xFF202124),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SupplyTinyBadge extends StatelessWidget {
  const _SupplyTinyBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SupplyEmptyCard extends StatelessWidget {
  const _SupplyEmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF66766D)),
      ),
    );
  }
}

class _SupplyError extends StatelessWidget {
  const _SupplyError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF66766D)),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF173729),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }
}

InputDecoration _supplyInputDecoration(String label, {String? suffixText}) {
  return InputDecoration(
    labelText: label,
    suffixText: suffixText,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: const BorderSide(color: Color(0xFFE5E5E5)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: const BorderSide(color: Color(0xFF1E88E5), width: 1.2),
    ),
  );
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

List<Map<String, dynamic>> _nestedDataList(
  Map<String, dynamic> data,
  String key,
) {
  final raw = data[key];
  if (raw is! List) {
    return const [];
  }
  return raw
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();
}

Map<String, dynamic> _responseMap(Map<String, dynamic> response, String key) {
  final raw = response[key];
  if (raw is Map) {
    return Map<String, dynamic>.from(raw);
  }
  return const {};
}

Map<String, dynamic> _responseData(Map<String, dynamic> response) {
  final raw = response['data'];
  if (raw is Map) {
    return Map<String, dynamic>.from(raw);
  }
  return const {};
}

dynamic _firstExistingValue(Map<String, dynamic> data, List<String> keys) {
  for (final key in keys) {
    if (data.containsKey(key) && data[key] != null) {
      return data[key];
    }
  }
  return null;
}

String? _entityId(Map<String, dynamic> data, List<String> keys) {
  final value = _firstExistingValue(data, keys);
  final text = value?.toString().trim();
  if (text == null || text.isEmpty || text == 'null') {
    return null;
  }
  return text;
}

String _displayValue(Map<String, dynamic> data, List<String> keys) {
  final value = _firstExistingValue(data, keys);
  if (value is Map) {
    return _formatPlain(
      _firstExistingValue(value.cast<String, dynamic>(), ['name', 'title']),
    );
  }
  final plain = _formatPlain(value);
  return plain == '0' ? 'Без названия' : plain;
}

String _formatPlain(dynamic value) {
  if (value == null) {
    return '0';
  }
  final text = value.toString().trim();
  return text.isEmpty || text == 'null' ? '0' : text;
}

String _valueText(Map<String, dynamic> item, List<String> keys) {
  final value = _firstExistingValue(item, keys);
  if (value == null) return '';
  final text = value.toString().trim();
  return text == 'null' ? '' : text;
}

String? _nestedEntityId(dynamic value) {
  if (value is Map) {
    return _entityId(Map<String, dynamic>.from(value), const ['id']);
  }
  return null;
}

String _formatMoney(dynamic value) {
  final amount = _asDouble(value);
  final formatter = NumberFormat.decimalPattern('ru_RU');
  return '${formatter.format(amount)} ₸';
}

String _formatQuantity(dynamic value) {
  final amount = _asDouble(value);
  if (amount % 1 == 0) {
    return amount.toInt().toString();
  }
  return amount
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String _numberInputText(double value) {
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

int _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double _asDouble(dynamic value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

bool _asBool(dynamic value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  final text = value?.toString().toLowerCase().trim();
  return text == 'true' || text == '1' || text == 'completed' || text == 'yes';
}

Map<String, dynamic>? _findMapById(
  List<Map<String, dynamic>> items,
  String? id,
  List<String> keys,
) {
  if (id == null) {
    return null;
  }
  for (final item in items) {
    if (_entityId(item, keys) == id) {
      return item;
    }
  }
  return null;
}

DirectorStore? _findStoreById(List<DirectorStore> stores, String? id) {
  if (id == null) {
    return null;
  }
  for (final store in stores) {
    if (store.id == id) {
      return store;
    }
  }
  return null;
}

DirectorStore? _firstActiveStore(List<DirectorStore> stores) {
  if (stores.isEmpty) {
    return null;
  }
  for (final store in stores) {
    if (store.isActive) {
      return store;
    }
  }
  return stores.first;
}
