import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import '../../core/di/injection.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../data/datasources/local/auth_local_data_source.dart';
import '../../domain/entities/director_organization.dart';
import '../../domain/entities/director_store.dart';
import '../widgets/barcode_scanner_page.dart';
import '../widgets/blue_filter_button.dart';
import '../widgets/classic_date_picker_theme.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({
    super.key,
    required this.organization,
    this.selectedStore,
  });

  final DirectorOrganization organization;
  final DirectorStore? selectedStore;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _dateFormatter = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _inventories = const [];
  Map<String, dynamic> _summary = const {};

  @override
  void initState() {
    super.initState();
    _loadInventories();
  }

  Future<void> _loadInventories() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/inventories',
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
        _inventories = _dataList(response);
        _summary = _responseMap(response, 'summary');
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить инвентаризации: $error');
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

  Future<void> _openCreateInventory() async {
    final shouldReload = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder:
            (_) => _InventoryFormPage(
              organization: widget.organization,
              selectedStore: widget.selectedStore,
            ),
      ),
    );
    if (shouldReload == true && mounted) {
      _loadInventories();
    }
  }

  Future<void> _openInventoryDetail(Map<String, dynamic> inventory) async {
    final inventoryId = _entityId(inventory, const ['id', 'inventory_id']);
    if (inventoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть инвентаризацию')),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => _InventoryDetailPage(
              organizationId: widget.organization.id,
              inventoryId: inventoryId,
            ),
      ),
    );
  }

  String _inventoryTitle(Map<String, dynamic> inventory) {
    final number = _formatPlain(
      _firstExistingValue(inventory, const ['number', 'document_number', 'id']),
    );
    return number == '0' ? 'Инвентаризация' : 'Инвентаризация №$number';
  }

  String _inventoryDate(Map<String, dynamic> inventory) {
    final raw = _firstExistingValue(inventory, const [
      'date',
      'created_at',
      'createdAt',
    ]);
    if (raw == null) {
      return 'Дата не указана';
    }
    final parsed = DateTime.tryParse(raw.toString());
    if (parsed == null) {
      return raw.toString();
    }
    return _dateFormatter.format(parsed);
  }

  bool _inventoryCompleted(Map<String, dynamic> inventory) {
    final raw = _firstExistingValue(inventory, const [
      'completed',
      'is_completed',
      'status',
    ]);
    if (raw is bool) {
      return raw;
    }
    final text = raw?.toString().toLowerCase().trim();
    return text == 'true' ||
        text == 'completed' ||
        text == 'done' ||
        text == '1';
  }

  String _inventorySubtitle(Map<String, dynamic> inventory) {
    final warehouse = _displayInventoryValue(inventory, const [
      'warehouse_name',
      'warehouse',
    ]);
    final store = _displayInventoryValue(inventory, const [
      'store_name',
      'store',
    ]);
    final parts = [
      if (store != 'Без названия') store,
      if (warehouse != 'Без названия') warehouse,
    ];
    return parts.isEmpty ? _inventoryDate(inventory) : parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: const Color(0xFF202124),
      fontWeight: FontWeight.w800,
    );
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF202124)),
        ),
        title: const Text(
          'Инвентаризация',
          style: TextStyle(
            color: Color(0xFF202124),
            fontWeight: FontWeight.w800,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE5E5E5)),
        ),
      ),
      body: SafeArea(
        top: false,
        child:
            _isLoading
                ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFF173729)),
                )
                : _errorMessage != null
                ? _InventoryError(
                  message: _errorMessage!,
                  onRetry: _loadInventories,
                )
                : RefreshIndicator(
                  color: const Color(0xFF173729),
                  onRefresh: _loadInventories,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _openCreateInventory,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color.fromARGB(255, 0, 0, 0),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text(
                            'Создать инвентаризацию',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _InventorySummaryGrid(summary: _summary),
                      const SizedBox(height: 18),
                      Text('Инвентаризации', style: titleStyle),
                      const SizedBox(height: 10),
                      if (_inventories.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAFAFA),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFE5E5E5)),
                          ),
                          child: Text(
                            'Инвентаризации пока не созданы',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: const Color(0xFF66766D)),
                          ),
                        )
                      else
                        for (final inventory in _inventories) ...[
                          _InventoryListCard(
                            title: _inventoryTitle(inventory),
                            date: _inventoryDate(inventory),
                            subtitle: _inventorySubtitle(inventory),
                            completed: _inventoryCompleted(inventory),
                            itemsCount: _asInt(
                              _firstExistingValue(inventory, const [
                                'items_count',
                              ]),
                            ),
                            amountArrival: _firstExistingValue(
                              inventory,
                              const ['amount_arrival'],
                            ),
                            amountSelling: _firstExistingValue(
                              inventory,
                              const ['amount_selling'],
                            ),
                            onTap: () => _openInventoryDetail(inventory),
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

class _InventoryListCard extends StatelessWidget {
  const _InventoryListCard({
    required this.title,
    required this.date,
    required this.subtitle,
    required this.completed,
    required this.itemsCount,
    required this.amountArrival,
    required this.amountSelling,
    required this.onTap,
  });

  final String title;
  final String date;
  final String subtitle;
  final bool completed;
  final int itemsCount;
  final dynamic amountArrival;
  final dynamic amountSelling;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final statusColor =
        completed ? const Color(0xFF1E8E3E) : const Color(0xFF66766D);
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
                Icons.inventory_2_outlined,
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
                      _InventoryTinyBadge(
                        text: completed ? 'Завершена' : 'Черновик',
                        color: statusColor,
                      ),
                      _InventoryTinyBadge(
                        text: '$itemsCount тов.',
                        color: const Color(0xFF66766D),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _InventoryMetric(
                          label: 'Закуп',
                          value: _formatMoney(amountArrival),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _InventoryMetric(
                          label: 'Продажа',
                          value: _formatMoney(amountSelling),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF66766D)),
          ],
        ),
      ),
    );
  }
}

class _InventoryTinyBadge extends StatelessWidget {
  const _InventoryTinyBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _InventorySummaryGrid extends StatelessWidget {
  const _InventorySummaryGrid({required this.summary});

  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.35,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      children: [
        _InventorySummaryTile(
          label: 'Всего',
          value: _formatPlain(summary['total_count']),
        ),
        _InventorySummaryTile(
          label: 'Завершены',
          value: _formatPlain(summary['completed_count']),
        ),
        // _InventorySummaryTile(
        //   label: 'Черновики',
        //   value: _formatPlain(summary['draft_count']),
        // ),
        _InventorySummaryTile(
          label: 'Закуп',
          value: _formatMoney(summary['total_arrival_amount']),
        ),
        _InventorySummaryTile(
          label: 'Продажа',
          value: _formatMoney(summary['total_selling_amount']),
        ),
      ],
    );
  }
}

class _InventorySummaryTile extends StatelessWidget {
  const _InventorySummaryTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: _InventoryMetric(label: label, value: value),
    );
  }
}

class _InventoryDetailPage extends StatefulWidget {
  const _InventoryDetailPage({
    required this.organizationId,
    required this.inventoryId,
  });

  final String organizationId;
  final String inventoryId;

  @override
  State<_InventoryDetailPage> createState() => _InventoryDetailPageState();
}

class _InventoryDetailPageState extends State<_InventoryDetailPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _dateFormatter = DateFormat('dd.MM.yyyy');

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic> _inventory = const {};
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/inventories/${widget.inventoryId}',
        query: {'organization_id': widget.organizationId},
      );
      final data = _responseData(response);
      if (!mounted) {
        return;
      }
      setState(() {
        _inventory = data;
        _items = _listFromValue(data['items']);
        _isLoading = false;
      });
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить инвентаризацию: $error');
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

  String _dateText() {
    final raw = _firstExistingValue(_inventory, const ['date', 'created_at']);
    if (raw == null) {
      return 'Дата не указана';
    }
    final parsed = DateTime.tryParse(raw.toString());
    return parsed == null ? raw.toString() : _dateFormatter.format(parsed);
  }

  bool _completed() {
    final raw = _inventory['completed'];
    if (raw is bool) {
      return raw;
    }
    final text = raw?.toString().toLowerCase().trim();
    return text == 'true' || text == '1' || text == 'completed';
  }

  @override
  Widget build(BuildContext context) {
    final title = _formatPlain(_inventory['number']);
    final completed = _completed();
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF202124)),
        ),
        title: Text(
          title == '0' ? 'Инвентаризация' : '№$title',
          style: const TextStyle(
            color: Color(0xFF202124),
            fontWeight: FontWeight.w800,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE5E5E5)),
        ),
      ),
      body: SafeArea(
        top: false,
        child:
            _isLoading
                ? const Center(
                  child: CircularProgressIndicator(color: Color(0xFF173729)),
                )
                : _errorMessage != null
                ? _InventoryError(message: _errorMessage!, onRetry: _loadDetail)
                : RefreshIndicator(
                  color: const Color(0xFF173729),
                  onRefresh: _loadDetail,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _InventoryDetailHeader(
                        number: title,
                        date: _dateText(),
                        warehouse: _formatPlain(_inventory['warehouse_name']),
                        note: _formatPlain(_inventory['note']),
                        completed: completed,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _InventorySummaryTile(
                              label: 'Закуп',
                              value: _formatMoney(_inventory['amount_arrival']),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _InventorySummaryTile(
                              label: 'Продажа',
                              value: _formatMoney(_inventory['amount_selling']),
                            ),
                          ),
                        ],
                      ),
                      if (_inventory['supply_id'] != null ||
                          _inventory['decommission_id'] != null) ...[
                        // const SizedBox(height: 12),
                        // Wrap(
                        //   spacing: 8,
                        //   runSpacing: 8,
                        //   children: [
                        //     if (_inventory['supply_id'] != null)
                        //       const _InventoryTinyBadge(
                        //         text: 'Создана приемка',
                        //         color: Color(0xFF1E8E3E),
                        //       ),
                        //     if (_inventory['decommission_id'] != null)
                        //       const _InventoryTinyBadge(
                        //         text: 'Создано списание',
                        //         color: Color(0xFFE53935),
                        //       ),
                        //   ],
                        // ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        'Товары',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      if (_items.isEmpty)
                        Text(
                          'Нет товаров',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: const Color(0xFF66766D)),
                        )
                      else
                        for (final item in _items) ...[
                          _InventoryDetailItemCard(item: item),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
      ),
    );
  }
}

class _InventoryDetailHeader extends StatelessWidget {
  const _InventoryDetailHeader({
    required this.number,
    required this.date,
    required this.warehouse,
    required this.note,
    required this.completed,
  });

  final String number;
  final String date;
  final String warehouse;
  final String note;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final statusColor =
        completed ? const Color(0xFF1E8E3E) : const Color(0xFF66766D);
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
                  number == '0' ? 'Инвентаризация' : 'Инвентаризация №$number',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: const Color(0xFF202124),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _InventoryTinyBadge(
                text: completed ? 'Завершена' : 'Черновик',
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _InventoryMetric(label: 'Дата', value: date),
          const SizedBox(height: 10),
          _InventoryMetric(
            label: 'Склад',
            value: warehouse == '0' ? 'Не указан' : warehouse,
          ),
          if (note != '0') ...[
            const SizedBox(height: 10),
            Text(
              note,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF202124)),
            ),
          ],
        ],
      ),
    );
  }
}

class _InventoryDetailItemCard extends StatelessWidget {
  const _InventoryDetailItemCard({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final expected = _asNum(item['expected_quantity']) ?? 0;
    final actual = _asNum(item['actual_quantity']) ?? 0;
    final difference = actual - expected;
    final differenceColor =
        difference > 0
            ? const Color(0xFF1E8E3E)
            : difference < 0
            ? const Color(0xFFE53935)
            : const Color(0xFF66766D);
    final differenceText =
        difference > 0
            ? '+${_formatQuantity(difference)}'
            : _formatQuantity(difference);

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
          _InventoryProductTitle(item: item),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _InventoryMetric(
                  label: 'Ожидаемое',
                  value: _formatQuantity(expected),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _InventoryMetric(
                  label: 'Фактическое',
                  value: _formatQuantity(actual),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _InventoryMetric(
                  label: 'Разница',
                  value: differenceText,
                  valueColor: differenceColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _InventoryMetric(
                  label: 'Закуп',
                  value: _formatMoney(item['arrival_price']),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _InventoryMetric(
                  label: 'Продажа',
                  value: _formatMoney(item['selling_price']),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InventoryFormPage extends StatefulWidget {
  const _InventoryFormPage({required this.organization, this.selectedStore});

  final DirectorOrganization organization;
  final DirectorStore? selectedStore;

  @override
  State<_InventoryFormPage> createState() => _InventoryFormPageState();
}

class _InventoryFormPageState extends State<_InventoryFormPage> {
  final _apiClient = getIt<ApiClient>();
  final _authLocalDataSource = getIt<AuthLocalDataSource>();
  final _dateFormatter = DateFormat('yyyy-MM-dd');
  final _noteController = TextEditingController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  bool _isLoading = true;
  bool _isSearching = false;
  bool _isSubmittingDraft = false;
  bool _isSubmittingComplete = false;
  String? _errorMessage;
  DateTime _date = DateTime.now();
  DirectorStore? _store;
  Map<String, dynamic>? _warehouse;
  List<Map<String, dynamic>> _warehouses = const [];
  List<Map<String, dynamic>> _searchResults = const [];
  final List<_InventoryItemDraft> _items = [];
  int _searchGeneration = 0;

  bool get _isCompleted => false;
  bool get _isReadOnly => _isCompleted;

  @override
  void initState() {
    super.initState();
    _store =
        widget.selectedStore ?? _firstActiveStore(widget.organization.stores);
    _loadWarehouses();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _noteController.dispose();
    _searchController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _loadWarehouses() async {
    _searchDebounce?.cancel();
    setState(() {
      _searchGeneration++;
      _isLoading = true;
      _errorMessage = null;
      _warehouse = null;
      _searchResults = const [];
    });

    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/warehouses',
        query: {
          'organization_id': widget.organization.id,
          if (_store != null) 'store_id': _store!.id,
        },
      );
      final warehouses = _dataList(response);
      if (!mounted) {
        return;
      }
      setState(() {
        _warehouses = warehouses;
        _warehouse = warehouses.isEmpty ? null : warehouses.first;
        _isLoading = false;
      });
      _scheduleSearch(_searchController.text);
    } on AppException catch (exception) {
      _showError(exception.message);
    } catch (error) {
      _showError('Не удалось загрузить склады: $error');
    }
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
      () => _searchProducts(query: query, showSelectionError: false),
    );
  }

  Future<void> _searchProducts({
    String? query,
    bool showSelectionError = true,
  }) async {
    final searchQuery = query ?? _searchController.text.trim();
    final generation = ++_searchGeneration;
    final warehouse = _warehouse;
    final store = _store;
    if (warehouse == null || store == null) {
      if (showSelectionError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Выберите магазин и склад')),
        );
      }
      return;
    }
    if (searchQuery.isEmpty) {
      setState(() => _searchResults = const []);
      return;
    }

    setState(() => _isSearching = true);
    try {
      final token = await _requireToken();
      final response = await _getMap(
        token: token,
        path: '/api/director/warehouse-statistics',
        query: {
          'organization_id': widget.organization.id,
          'store_id': store.id,
          'warehouse_id': _entityId(warehouse, const ['id', 'warehouse_id']),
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
      if (!mounted || generation != _searchGeneration) {
        return;
      }
      setState(() => _isSearching = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(exception.message)));
    } catch (error) {
      if (!mounted || generation != _searchGeneration) {
        return;
      }
      setState(() => _isSearching = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось найти товары: $error')),
      );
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

  Future<void> _submit({required bool completed}) async {
    final store = _store;
    final warehouseId =
        _warehouse == null
            ? null
            : _entityId(_warehouse!, const ['id', 'warehouse_id']);
    if (store == null || warehouseId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите магазин и склад')));
      return;
    }
    if (_items.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Добавьте товары')));
      return;
    }
    for (final item in _items) {
      if (item.actualQuantity < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Фактическое количество не может быть меньше 0'),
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
      final data = {
        'date': _dateFormatter.format(_date),
        'note': _noteController.text.trim(),
        'warehouse_id': warehouseId,
        'store_id': store.id,
        'organization_id': widget.organization.id,
        'completed': completed,
        'items': _items.map((item) => item.toJson()).toList(),
      };
      final response = await _postMap(
        token: token,
        path: '/api/director/inventories',
        data: data,
      );
      if (!mounted) {
        return;
      }
      final number = _formatPlain(
        _firstExistingValue(_responseData(response), const ['number']),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            completed
                ? 'Инвентаризация завершена${number == '0' ? '' : ' №$number'}'
                : 'Инвентаризация сохранена${number == '0' ? '' : ' №$number'}',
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось сохранить инвентаризацию: $error'),
          ),
        );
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
    final productId = _entityId(product, const ['product_id', 'id']);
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

    setState(() => _items.add(_InventoryItemDraft.fromProduct(product)));
  }

  void _removeProduct(Map<String, dynamic> product) {
    final productId = _entityId(product, const ['product_id', 'id']);
    if (productId == null) {
      return;
    }

    for (final item in _items) {
      if (item.productId == productId) {
        _removeItem(item);
        return;
      }
    }
  }

  void _removeItem(_InventoryItemDraft item) {
    setState(() => _items.remove(item));
    item.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          titleSpacing: 0,
          leading: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Color(0xFF202124),
            ),
          ),
          title: const Text(
            'Создание инвентаризации',
            style: TextStyle(
              color: Color(0xFF202124),
              fontWeight: FontWeight.w800,
            ),
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xFFE5E5E5)),
          ),
        ),
        body: SafeArea(
          top: false,
          child:
              _isLoading
                  ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF173729)),
                  )
                  : _errorMessage != null
                  ? _InventoryError(
                    message: _errorMessage!,
                    onRetry: _loadWarehouses,
                  )
                  : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _InventorySearchField(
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
                      if (_searchResults.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _InventorySearchResults(
                          items: _searchResults,
                          selectedProductIds:
                              _items.map((item) => item.productId).toSet(),
                          onAdd: _isReadOnly ? null : _addProduct,
                          onRemove: _isReadOnly ? null : _removeProduct,
                        ),
                      ],
                      const SizedBox(height: 14),
                      _InventoryDocumentCard(
                        dateText: DateFormat('dd.MM.yyyy').format(_date),
                        organizationName: widget.organization.name,
                        store: _store,
                        stores: widget.organization.stores,
                        storeLocked: widget.selectedStore != null,
                        warehouse: _warehouse,
                        warehouses: _warehouses,
                        noteController: _noteController,
                        isReadOnly: _isReadOnly,
                        onDateTap: _pickDate,
                        onStoreChanged: (store) {
                          setState(() => _store = store);
                          _loadWarehouses();
                        },
                        onWarehouseChanged: (warehouse) {
                          setState(() {
                            _warehouse = warehouse;
                            _searchResults = const [];
                          });
                          _scheduleSearch(_searchController.text);
                        },
                      ),
                      const SizedBox(height: 18),
                      _InventoryItemsList(
                        items: _items,
                        isReadOnly: _isReadOnly,
                        onRemove: _removeItem,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 18),
                      _InventoryActions(
                        isDraftLoading: _isSubmittingDraft,
                        isCompleteLoading: _isSubmittingComplete,
                        isDisabled: _isReadOnly,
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
    if (_isReadOnly) {
      return;
    }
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

class _InventoryDocumentCard extends StatelessWidget {
  const _InventoryDocumentCard({
    required this.dateText,
    required this.organizationName,
    required this.store,
    required this.stores,
    required this.storeLocked,
    required this.warehouse,
    required this.warehouses,
    required this.noteController,
    required this.isReadOnly,
    required this.onDateTap,
    required this.onStoreChanged,
    required this.onWarehouseChanged,
  });

  final String dateText;
  final String organizationName;
  final DirectorStore? store;
  final List<DirectorStore> stores;
  final bool storeLocked;
  final Map<String, dynamic>? warehouse;
  final List<Map<String, dynamic>> warehouses;
  final TextEditingController noteController;
  final bool isReadOnly;
  final VoidCallback onDateTap;
  final ValueChanged<DirectorStore?> onStoreChanged;
  final ValueChanged<Map<String, dynamic>?> onWarehouseChanged;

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
              const _InventoryStatusBadge(completed: false),
            ],
          ),
          const SizedBox(height: 12),
          BlueFilterButton(
            label: dateText,
            icon: Icons.event_rounded,
            onTap: isReadOnly ? () {} : onDateTap,
          ),
          const SizedBox(height: 15),
          _InventoryReadOnlyField(
            label: 'Организация',
            value: organizationName,
          ),
          const SizedBox(height: 15),
          if (storeLocked)
            _InventoryReadOnlyField(label: 'Магазин', value: store?.name ?? '')
          else
            _InventoryDropdown<DirectorStore>(
              label: 'Магазин',
              value: store,
              items: stores,
              itemLabel: (store) => store.name,
              onChanged: isReadOnly ? null : onStoreChanged,
            ),
          const SizedBox(height: 15),
          _InventoryDropdown<Map<String, dynamic>>(
            label: 'Склад',
            value: warehouses.contains(warehouse) ? warehouse : null,
            items: warehouses,
            itemLabel:
                (warehouse) => _displayName(warehouse, const ['name', 'title']),
            onChanged: isReadOnly ? null : onWarehouseChanged,
          ),
          const SizedBox(height: 15),
          TextField(
            controller: noteController,
            readOnly: isReadOnly,
            minLines: 2,
            maxLines: 3,
            decoration: _inventoryInputDecoration('Комментарий'),
          ),
        ],
      ),
    );
  }
}

class _InventoryReadOnlyField extends StatelessWidget {
  const _InventoryReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: _inventoryInputDecoration(label),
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

class _InventoryDropdown<T> extends StatelessWidget {
  const _InventoryDropdown({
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
  final ValueChanged<T?>? onChanged;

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
      decoration: _inventoryInputDecoration(label),
    );
  }
}

class _InventoryStatusBadge extends StatelessWidget {
  const _InventoryStatusBadge({required this.completed});

  final bool completed;

  @override
  Widget build(BuildContext context) {
    final color = completed ? const Color(0xFF1E8E3E) : const Color(0xFF66766D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        completed ? 'Завершена' : 'Черновик',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _InventorySearchField extends StatelessWidget {
  const _InventorySearchField({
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

class _InventorySearchResults extends StatelessWidget {
  const _InventorySearchResults({
    required this.items,
    required this.selectedProductIds,
    required this.onAdd,
    required this.onRemove,
  });

  final List<Map<String, dynamic>> items;
  final Set<String> selectedProductIds;
  final ValueChanged<Map<String, dynamic>>? onAdd;
  final ValueChanged<Map<String, dynamic>>? onRemove;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xFFFAFAFA)),
      child: Column(
        children: [
          for (final item in items)
            Builder(
              builder: (context) {
                final productId = _entityId(item, const ['product_id', 'id']);
                final isSelected =
                    productId != null && selectedProductIds.contains(productId);
                final onPressed =
                    isSelected
                        ? onRemove == null
                            ? null
                            : () => onRemove!(item)
                        : onAdd == null
                        ? null
                        : () => onAdd!(item);

                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE5E5E5)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: _InventoryProductTitle(item: item)),
                      IconButton(
                        onPressed: onPressed,
                        icon: Icon(
                          isSelected
                              ? Icons.remove_circle_outline_rounded
                              : Icons.add_circle_outline_rounded,
                          color:
                              isSelected
                                  ? const Color(0xFFE53935)
                                  : const Color(0xFF1E88E5),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _InventoryItemsList extends StatelessWidget {
  const _InventoryItemsList({
    required this.items,
    required this.isReadOnly,
    required this.onRemove,
    required this.onChanged,
  });

  final List<_InventoryItemDraft> items;
  final bool isReadOnly;
  final ValueChanged<_InventoryItemDraft> onRemove;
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
        Text('Товары', style: titleStyle),
        const SizedBox(height: 10),
        for (final item in items) ...[
          _InventoryItemCard(
            item: item,
            isReadOnly: isReadOnly,
            onRemove: () => onRemove(item),
            onChanged: onChanged,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _InventoryItemCard extends StatelessWidget {
  const _InventoryItemCard({
    required this.item,
    required this.isReadOnly,
    required this.onRemove,
    required this.onChanged,
  });

  final _InventoryItemDraft item;
  final bool isReadOnly;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final difference = item.difference;
    final differenceColor =
        difference > 0
            ? const Color(0xFF1E8E3E)
            : difference < 0
            ? const Color(0xFFE53935)
            : const Color(0xFF66766D);
    final differenceText =
        difference > 0
            ? '+${_formatQuantity(difference)}'
            : _formatQuantity(difference);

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
              Expanded(child: _InventoryProductTitle(item: item.source)),
              if (!isReadOnly)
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
                child: _InventoryMetric(
                  label: 'Ожидаемое',
                  value: _formatQuantity(item.expectedQuantity),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: item.actualController,
                  readOnly: isReadOnly,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => onChanged(),
                  decoration: _inventoryInputDecoration('Фактическое'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _InventoryMetric(
                  label: 'Расхождение',
                  value: differenceText,
                  valueColor: differenceColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _InventoryMetric(
                  label: 'Закуп',
                  value: _formatMoney(item.arrivalPrice),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _InventoryMetric(
                  label: 'Продажа',
                  value: _formatMoney(item.sellingPrice),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InventoryProductTitle extends StatelessWidget {
  const _InventoryProductTitle({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _displayName(item, const ['name', 'product_name', 'title']),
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
            _firstExistingValue(item, const ['barcode', 'bar_code']),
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

class _InventoryMetric extends StatelessWidget {
  const _InventoryMetric({
    required this.label,
    required this.value,
    this.valueColor = const Color(0xFF202124),
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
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
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: valueColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _InventoryActions extends StatelessWidget {
  const _InventoryActions({
    required this.isDraftLoading,
    required this.isCompleteLoading,
    required this.isDisabled,
    required this.onSaveDraft,
    required this.onComplete,
  });

  final bool isDraftLoading;
  final bool isCompleteLoading;
  final bool isDisabled;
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
              onPressed: isDisabled || anyLoading ? null : onSaveDraft,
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
              onPressed: isDisabled || anyLoading ? null : onComplete,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1E8E3E),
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

class _InventoryError extends StatelessWidget {
  const _InventoryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7F2),
            borderRadius: BorderRadius.circular(6),
          ),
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
      ],
    );
  }
}

class _InventoryItemDraft {
  _InventoryItemDraft({
    required this.source,
    required this.productId,
    required this.expectedQuantity,
    required this.arrivalPrice,
    required this.sellingPrice,
  }) : actualController = TextEditingController(
         text: _formatQuantity(expectedQuantity),
       );

  factory _InventoryItemDraft.fromProduct(Map<String, dynamic> product) {
    final expected =
        _asNum(
          _firstExistingValue(product, const ['quantity', 'qty', 'stock']),
        ) ??
        0;
    return _InventoryItemDraft(
      source: product,
      productId: _entityId(product, const ['product_id', 'id'])!,
      expectedQuantity: expected,
      arrivalPrice:
          _asNum(
            _firstExistingValue(product, const [
              'arrival_price',
              'arrival_cost',
              'cost_price',
              'purchase_price',
            ]),
          ) ??
          0,
      sellingPrice:
          _asNum(
            _firstExistingValue(product, const [
              'selling_price',
              'price',
              'retail_price',
            ]),
          ) ??
          0,
    );
  }

  final Map<String, dynamic> source;
  final String productId;
  final num expectedQuantity;
  final num arrivalPrice;
  final num sellingPrice;
  final TextEditingController actualController;

  num get actualQuantity =>
      num.tryParse(actualController.text.trim().replaceAll(',', '.')) ?? 0;

  num get difference => actualQuantity - expectedQuantity;

  Map<String, dynamic> toJson() {
    return {
      'product_id': productId,
      'expected_quantity': expectedQuantity,
      'actual_quantity': actualQuantity,
      'arrival_price': arrivalPrice,
      'selling_price': sellingPrice,
    };
  }

  void dispose() {
    actualController.dispose();
  }
}

InputDecoration _inventoryInputDecoration(String label) {
  return InputDecoration(
    labelText: label,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: const BorderSide(color: Color(0xFFE5E5E5), width: 1.1),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: const BorderSide(color: Color(0xFF173729), width: 1.2),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: const BorderSide(color: Color(0xFFE5E5E5), width: 1.1),
    ),
  );
}

DirectorStore? _firstActiveStore(List<DirectorStore> stores) {
  for (final store in stores) {
    if (store.isActive) {
      return store;
    }
  }
  return stores.isEmpty ? null : stores.first;
}

List<Map<String, dynamic>> _dataList(Map<String, dynamic> response) {
  final raw = response['data'];
  return _listFromValue(raw);
}

List<Map<String, dynamic>> _listFromValue(dynamic raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }
  if (raw is Map) {
    for (final key in const ['data', 'items', 'inventories', 'products']) {
      final nested = raw[key];
      if (nested is List) {
        return nested
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    }
  }
  return const [];
}

Map<String, dynamic> _responseData(Map<String, dynamic> response) {
  final data = response['data'];
  return data is Map ? Map<String, dynamic>.from(data) : const {};
}

Map<String, dynamic> _responseMap(Map<String, dynamic> response, String key) {
  final data = response[key];
  return data is Map ? Map<String, dynamic>.from(data) : const {};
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

String? _stringId(dynamic value) {
  if (value == null) {
    return null;
  }
  final raw = value.toString().trim();
  return raw.isEmpty ? null : raw;
}

String _displayName(Map<String, dynamic> item, List<String> keys) {
  final value = _firstExistingValue(item, keys);
  final formatted = _formatPlain(value);
  return formatted == '0' ? 'Без названия' : formatted;
}

String _displayInventoryValue(Map<String, dynamic> item, List<String> keys) {
  final value = _firstExistingValue(item, keys);
  if (value is Map) {
    return _displayName(Map<String, dynamic>.from(value), const [
      'name',
      'title',
    ]);
  }
  final formatted = _formatPlain(value);
  return formatted == '0' ? 'Без названия' : formatted;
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

num? _asNum(dynamic value) {
  if (value is num) {
    return value;
  }
  if (value == null) {
    return null;
  }
  return num.tryParse(value.toString().replaceAll(',', '.'));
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

String _formatPlain(dynamic value) {
  if (value == null) {
    return '0';
  }
  final text = value.toString().trim();
  return text.isEmpty ? '0' : text;
}

String _formatMoney(dynamic value) => '${_formatDecimal(value)}₸';

String _formatQuantity(dynamic value) => _formatDecimal(value);

String _formatDecimal(dynamic value) {
  final number = _asNum(value);
  if (number == null) {
    return '0';
  }
  if (number % 1 == 0) {
    return number.toInt().toString();
  }
  return number.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}
