import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'invoice_ocr.dart';
import 'invoice_catalog_matcher.dart';
import 'invoice_parser.dart';
import 'invoice_quantity.dart';

typedef InvoiceProductPicker =
    Future<Map<String, dynamic>?> Function(
      BuildContext context,
      String query,
      Set<String> selectedIds,
    );

class InvoiceImportItem {
  InvoiceImportItem(this.product, this.quantity, this.price);
  final Map<String, dynamic> product;
  final double quantity, price;
}

class InvoiceScanPage extends StatefulWidget {
  const InvoiceScanPage({
    super.key,
    required this.pickProduct,
    required this.searchProducts,
    required this.existingProductIds,
    this.initialSource,
  });
  final InvoiceProductPicker pickProduct;
  final Future<List<Map<String, dynamic>>> Function(String name) searchProducts;
  final Set<String> existingProductIds;
  final ImageSource? initialSource;
  @override
  State<InvoiceScanPage> createState() => _InvoiceScanPageState();
}

class _ReviewRow {
  _ReviewRow(this.source)
    : name = TextEditingController(text: source.name),
      quantity = TextEditingController(
        text: formatInvoiceQuantity(source.quantity),
      ),
      price = TextEditingController(
        text:
            source.price
                ?.toStringAsFixed(6)
                .replaceFirst(RegExp(r'\.?0+$'), '') ??
            '',
      );
  final InvoiceRow source;
  final TextEditingController name, quantity, price;
  Map<String, dynamic>? product;
  bool include = true;
  String matchStatus = '';
  bool autoMatched = false;
  String? get id => (product?['id'] ?? product?['product_id'])?.toString();
  void dispose() {
    name.dispose();
    quantity.dispose();
    price.dispose();
  }
}

class _InvoiceScanPageState extends State<InvoiceScanPage> {
  XFile? _photo;
  int _rotation = 0;
  bool _busy = false;
  bool _picking = false;
  bool _onlyUnmatched = false;
  bool _confirmed = false;
  String _progressText = 'Распознавание…';
  String? _error;
  ParsedInvoice? _result;
  final List<_ReviewRow> _rows = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialSource != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pick(widget.initialSource!);
      });
    }
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _clearResult() {
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
    _result = null;
    _confirmed = false;
    _error = null;
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking || _busy) return;
    setState(() => _picking = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 4096,
        maxHeight: 4096,
        imageQuality: 95,
      );
      if (photo == null || !mounted) return;
      setState(() {
        _clearResult();
        _photo = photo;
        _rotation = 0;
      });
    } on PlatformException {
      if (mounted) {
        setState(
          () =>
              _error =
                  'Не удалось открыть камеру или фото. Проверьте разрешения приложения.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _recognize() async {
    final photo = _photo;
    if (photo == null) return;
    setState(() {
      _clearResult();
      _busy = true;
      _progressText = 'Распознавание…';
    });
    try {
      final result = await InvoiceOcr().recognize(
        photo.path,
        _rotation,
        onProgress: (text) {
          if (mounted) setState(() => _progressText = text);
        },
      );
      if (!mounted) return;
      final review = result.rows.map(_ReviewRow.new).toList();
      var adopted = false;
      try {
        final selectedIds = {...widget.existingProductIds};
        final cache = <String, List<Map<String, dynamic>>>{};
        for (var i = 0; i < review.length; i++) {
          if (!mounted) return;
          setState(
            () => _progressText = 'Поиск товаров: ${i + 1}/${review.length}',
          );
          final row = review[i];
          final query = row.name.text.trim();
          if (query.isEmpty) continue;
          try {
            final cacheKey = query;
            final candidates =
                cache[cacheKey] ?? await widget.searchProducts(query);
            cache[cacheKey] = candidates;
            final match = matchInvoiceProductByName(
              name: query,
              candidates: candidates,
              excludedIds: selectedIds,
            );
            switch (match.kind) {
              case InvoiceCatalogMatchKind.matched:
                row.product = match.product;
                row.autoMatched = true;
                row.matchStatus =
                    'Выбрано автоматически: точное совпадение названия';
                selectedIds.add(invoiceProductId(match.product!)!);
              case InvoiceCatalogMatchKind.notFound:
                row.matchStatus =
                    'Точного совпадения нет. Выберите товар из каталога.';
              case InvoiceCatalogMatchKind.ambiguous:
                row.matchStatus =
                    'Несколько товаров с таким названием. Уточните выбор.';
              case InvoiceCatalogMatchKind.alreadySelected:
                row.matchStatus =
                    'Товар уже есть в приёмке. Объедините количество вручную.';
            }
          } catch (_) {
            row.matchStatus =
                'Не удалось проверить каталог. Выберите товар вручную.';
          }
        }
        if (!mounted) return;
        setState(() {
          _result = result;
          _rows.addAll(review);
          adopted = true;
        });
      } finally {
        if (!adopted) {
          for (final row in review) {
            row.dispose();
          }
        }
      }
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _error =
                  error is PlatformException
                      ? error.message
                      : error is FormatException
                      ? error.message
                      : 'Не удалось прочитать документ. Попробуйте переснять.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _match(_ReviewRow row) async {
    final ids = {
      ...widget.existingProductIds,
      ..._rows
          .where((r) => r != row && r.include)
          .map((r) => r.id)
          .whereType<String>(),
    };
    final product = await widget.pickProduct(
      context,
      RegExp(r'^\d{13,14}$').hasMatch(row.source.code)
          ? row.source.code
          : row.name.text.trim(),
      ids,
    );
    if (!mounted || product == null) return;
    final id = (product['id'] ?? product['product_id'])?.toString();
    if (id == null || id.isEmpty || ids.contains(id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Этот товар уже выбран. Объедините количество вручную в приёмке.',
          ),
        ),
      );
      return;
    }
    setState(() {
      row.product = product;
      row.autoMatched = false;
      row.matchStatus = 'Выбрано вручную';
      _confirmed = false;
    });
  }

  void _apply() {
    final selected = _rows.where((r) => r.include).toList();
    final ids = <String>{...widget.existingProductIds};
    final items = <InvoiceImportItem>[];
    for (final row in selected) {
      final q = InvoiceParser.number(row.quantity.text);
      final p = InvoiceParser.number(row.price.text);
      final id = row.id;
      if (id == null ||
          ids.contains(id) ||
          !isWholeInvoiceQuantity(q) ||
          p == null ||
          p < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Для каждой включённой строки выберите товар, проверьте количество и цену. Повторы товаров не допускаются.',
            ),
          ),
        );
        return;
      }
      ids.add(id);
      items.add(InvoiceImportItem(row.product!, q!, p));
    }
    if (!_confirmed || items.isEmpty) return;
    Navigator.of(context).pop(items);
  }

  static const _green = Color(0xFF173729);
  static const _muted = Color(0xFF5D6A62);
  static const _border = Color(0xFFE2E9E5);

  String _money(double value) =>
      '${NumberFormat('#,##0.##', 'ru_RU').format(value)} ₸';

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: _muted, fontSize: 13),
    filled: true,
    fillColor: const Color(0xFFF6F8F6),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _green, width: 1.5),
    ),
  );

  double get _total => _rows
      .where((r) => r.include)
      .fold<double>(
        0,
        (sum, r) =>
            sum +
            (InvoiceParser.number(r.quantity.text) ?? 0) *
                (InvoiceParser.number(r.price.text) ?? 0),
      );

  bool get _ready {
    final included = _rows.where((r) => r.include).toList();
    return included.isNotEmpty &&
        included.every(
          (r) =>
              r.id != null &&
              isWholeInvoiceQuantity(InvoiceParser.number(r.quantity.text)) &&
              InvoiceParser.number(r.price.text) != null &&
              InvoiceParser.number(r.price.text)! >= 0,
        );
  }

  Widget _panel(Widget child, {Color color = Colors.white}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _border),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final matched = _rows.where((r) => r.product != null).length;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7F4),
        appBar: AppBar(
          title: const Text(
            'Добавление по накладной',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          backgroundColor: const Color(0xFFF4F7F4),
          foregroundColor: _green,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
        ),
        bottomNavigationBar:
            _busy
                ? null
                : _rows.isNotEmpty
                ? _bottomBar()
                : _photo != null && _result == null
                ? _recognizeBar()
                : null,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Row(
                  children: [
                    _step('1', 'Фото документа', _result == null),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(Icons.chevron_right, color: _muted, size: 18),
                    ),
                    _step('2', 'Проверка товаров', _result != null),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  _result != null
                      ? 'Проверьте товары'
                      : _photo != null
                      ? 'Всё хорошо видно?'
                      : 'Начнём с документа',
                  style: const TextStyle(
                    fontSize: 24,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: _green,
                    letterSpacing: -.7,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _result != null
                      ? 'Сверьте данные с накладной и выберите товары из каталога.'
                      : 'В кадре должна быть вся таблица, а текст и цифры — чёткими.',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                if (_photo == null)
                  _emptyPhoto()
                else if (_result == null)
                  _photoPanel()
                else
                  _documentTile(),
                if (_busy) ...[
                  const SizedBox(height: 16),
                  _panel(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _progressText,
                          style: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(
                          color: _green,
                          backgroundColor: _border,
                          minHeight: 5,
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Большая накладная обрабатывается дольше. Оставьте экран открытым.',
                          style: TextStyle(color: _muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  _notice(_error!, Icons.error_outline),
                ],
                if (_result != null) ...[
                  const SizedBox(height: 20),
                  _reviewSummary(),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Товары · ${_rows.length}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: _green,
                          ),
                        ),
                      ),
                      Text(
                        '$matched из ${_rows.length} выбрано',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_result!.documentTotal != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Итог в накладной: ${_result!.documentTotal!.toStringAsFixed(2)} ₸',
                        style: const TextStyle(
                          color: _green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (_result!.warnings.isNotEmpty)
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF6E3),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ExpansionTile(
                        shape: const Border(),
                        collapsedShape: const Border(),
                        leading: const Icon(
                          Icons.fact_check_outlined,
                          color: Color(0xFF986B24),
                        ),
                        title: const Text(
                          'Сверьте с оригиналом',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Проверьте строки, количество и цены',
                          style: TextStyle(fontSize: 12),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          18,
                          0,
                          18,
                          14,
                        ),
                        children: [
                          for (final text in _result!.warnings)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                text,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF805B24),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (_rows.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text('Все (${_rows.length})'),
                          selected: !_onlyUnmatched,
                          onSelected:
                              (_) => setState(() => _onlyUnmatched = false),
                        ),
                        ChoiceChip(
                          label: Text('Без товара (${_rows.length - matched})'),
                          selected: _onlyUnmatched,
                          onSelected:
                              (_) => setState(() => _onlyUnmatched = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < _rows.length; i++)
                      if (!_onlyUnmatched || _rows[i].product == null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _rowCard(_rows[i], i),
                        ),
                    if (_onlyUnmatched && matched == _rows.length)
                      _panel(
                        const Row(
                          children: [
                            Icon(Icons.check_circle_outline, color: _green),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Все товары выбраны из каталога',
                                style: TextStyle(color: _green),
                              ),
                            ),
                          ],
                        ),
                      ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: _green,
                      value: _confirmed,
                      onChanged: (v) => setState(() => _confirmed = v ?? false),
                      title: const Text(
                        'Я сверил товары, единицы, количество, цены и итог с накладной',
                        style: TextStyle(fontSize: 13, color: _green),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    const Text(
                      'После добавления вы сможете проверить и сохранить приёмку.',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _step(String number, String title, bool active) => Flexible(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: active ? _green : _border,
          child: Text(
            number,
            style: TextStyle(
              fontSize: 11,
              color: active ? Colors.white : _muted,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? _green : _muted,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _documentTile() => _panel(
    Row(
      children: [
        const Icon(Icons.description_outlined, color: _green),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Фото накладной',
                style: TextStyle(color: _green, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 4),
              Text(
                'Откройте для сверки с оригиналом',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Открыть фото накладной',
          onPressed: _showPhoto,
          icon: const Icon(Icons.open_in_full_rounded, color: _green),
        ),
        IconButton(
          tooltip: 'Заменить накладную',
          onPressed: _busy || _picking ? null : _changePhoto,
          icon: const Icon(Icons.swap_horiz_rounded, color: _green),
        ),
      ],
    ),
  );

  Widget _emptyPhoto() => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.description_outlined, size: 32, color: _green),
        const SizedBox(height: 16),
        const Text(
          'Загрузите фото накладной',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: _green,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Вся таблица должна попадать в кадр. Проверьте, что названия, количество и цены хорошо читаются.',
          style: TextStyle(color: _muted, height: 1.5),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 52),
            ),
            onPressed: _picking ? null : () => _pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(_picking ? 'Открываем фото…' : 'Выбрать из галереи'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: _green,
              minimumSize: const Size(0, 48),
            ),
            onPressed: _picking ? null : () => _pick(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('Сфотографировать'),
          ),
        ),
      ],
    ),
  );

  Widget _photoPanel() => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEDF2E8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.description_outlined,
                color: _green,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Оригинал накладной',
                    style: TextStyle(
                      color: _green,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Нажмите, чтобы увеличить',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Увеличить фото',
              onPressed: _showPhoto,
              icon: const Icon(
                Icons.open_in_full_rounded,
                color: _green,
                size: 20,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Material(
            color: const Color(0xFFEAF0EB),
            child: InkWell(
              onTap: _showPhoto,
              child: SizedBox(
                width: double.infinity,
                height: (MediaQuery.sizeOf(context).height * .36).clamp(
                  180.0,
                  360.0,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: RotatedBox(
                    quarterTurns: _rotation ~/ 90,
                    child: Image.file(File(_photo!.path), fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed:
                  _busy
                      ? null
                      : () => setState(() {
                        _rotation = (_rotation + 90) % 360;
                        _clearResult();
                      }),
              icon: const Icon(Icons.rotate_right_rounded, size: 19),
              label: const Text('Повернуть'),
            ),
            TextButton.icon(
              onPressed: _busy || _picking ? null : _changePhoto,
              icon: const Icon(Icons.swap_horiz_rounded, size: 19),
              label: const Text('Заменить фото'),
            ),
            if (_result != null)
              TextButton.icon(
                onPressed: _busy || _picking ? null : _recognize,
                icon: const Icon(Icons.refresh_rounded, size: 19),
                label: const Text('Повторить'),
              ),
          ],
        ),
        if (_result == null && !_busy)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: _muted),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Поверните фото, если текст расположен боком',
                    style: TextStyle(color: _muted, fontSize: 12, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Future<void> _changePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder:
          (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Заменить фото',
                      style: TextStyle(
                        color: _green,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.camera_alt_outlined,
                      color: _green,
                    ),
                    title: const Text('Сфотографировать'),
                    onTap: () => Navigator.pop(context, ImageSource.camera),
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.photo_library_outlined,
                      color: _green,
                    ),
                    title: const Text('Выбрать из галереи'),
                    onTap: () => Navigator.pop(context, ImageSource.gallery),
                  ),
                ],
              ),
            ),
          ),
    );
    if (source != null && mounted) await _pick(source);
  }

  Widget _recognizeBar() => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: _border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _picking ? null : _recognize,
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text(
                  'Распознать товары',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Распознавание фото — на вашем устройстве',
              style: TextStyle(color: _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _reviewSummary() {
    final included = _rows.where((r) => r.include).toList();
    final matched = included.where((r) => r.product != null).length;
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ИТОГО ПО ВЫБРАННЫМ СТРОКАМ',
            style: TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: .5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _money(_total),
            style: const TextStyle(
              color: _green,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: included.isEmpty ? 0 : matched / included.length,
            color: _green,
            backgroundColor: _border,
            minHeight: 4,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          Text(
            'Позиций: ${included.length} · Сопоставлено с каталогом: $matched',
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
        ],
      ),
    );
  }

  void _showPhoto() {
    showDialog<void>(
      context: context,
      builder:
          (context) => Dialog.fullscreen(
            backgroundColor: const Color(0xFF101D19),
            child: SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: 'Закрыть фото',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ),
                  Expanded(
                    child: InteractiveViewer(
                      minScale: .5,
                      maxScale: 6,
                      child: Center(
                        child: RotatedBox(
                          quarterTurns: _rotation ~/ 90,
                          child: Image.file(File(_photo!.path)),
                        ),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Разведите пальцы, чтобы увеличить',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _notice(String text, IconData icon) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF6E3),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: const Color(0xFF986B24), size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF805B24),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bottomBar() => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: _border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Выбрано: ${_rows.where((r) => r.include).length}',
                  style: const TextStyle(color: _muted),
                ),
                Text(
                  _money(_total),
                  style: const TextStyle(
                    color: _green,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                !_ready
                    ? 'Выберите товары и заполните количество и цены'
                    : !_confirmed
                    ? 'Подтвердите сверку с накладной выше'
                    : 'Всё готово к добавлению',
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _confirmed && _ready ? _apply : null,
                style: FilledButton.styleFrom(backgroundColor: _green),
                icon: const Icon(Icons.add),
                label: Text(
                  'Добавить товары · ${_rows.where((r) => r.include).length}',
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _rowCard(_ReviewRow row, int index) => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4F0),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${index + 1}'.padLeft(2, '0'),
                style: const TextStyle(
                  color: _green,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                row.product == null ? 'Выберите товар' : 'Товар выбран',
                style: TextStyle(
                  color: row.product == null ? const Color(0xFF986B24) : _green,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Checkbox(
              semanticLabel: 'Включить строку ${index + 1} в приёмку',
              value: row.include,
              activeColor: _green,
              onChanged:
                  (value) => setState(() {
                    row.include = value ?? false;
                    _confirmed = false;
                  }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: row.name,
          minLines: 1,
          maxLines: 4,
          decoration: _field('Название из накладной'),
          onChanged:
              (_) => setState(() {
                _confirmed = false;
                row.product = null;
                row.autoMatched = false;
                row.matchStatus =
                    'Название изменено. Выберите товар из каталога.';
              }),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.all(14),
              side: BorderSide(
                color: row.product == null ? _border : const Color(0xFFACCDB9),
              ),
            ),
            onPressed: row.include ? () => _match(row) : null,
            icon: Icon(
              row.product == null ? Icons.search : Icons.check_circle_outline,
              color: _green,
            ),
            label: Text(
              row.product == null
                  ? 'Найти в каталоге'
                  : (row.product!['name'] ?? 'Товар выбран').toString(),
              style: const TextStyle(color: _green),
              maxLines: 4,
            ),
          ),
        ),
        if (row.matchStatus.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              row.matchStatus,
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ),
        if (row.source.code.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Код: ${row.source.code}',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
        if (row.source.unit.isNotEmpty)
          Text(
            'В документе: ${row.source.unit}',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        if (row.source.warning.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _notice(row.source.warning, Icons.info_outline),
          ),
        if (row.source.quantity != null &&
            !isWholeInvoiceQuantity(row.source.quantity))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _notice(
              'Укажите целое количество по накладной.',
              Icons.info_outline,
            ),
          ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: row.quantity,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (oldValue, newValue) =>
                        RegExp(r'^\d*$').hasMatch(newValue.text)
                            ? newValue
                            : oldValue,
                  ),
                ],
                decoration: _field('Количество').copyWith(
                  errorText:
                      row.include &&
                              !isWholeInvoiceQuantity(
                                InvoiceParser.number(row.quantity.text),
                              )
                          ? 'Укажите целое число > 0'
                          : null,
                ),
                onChanged: (_) => setState(() => _confirmed = false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: row.price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _field('Цена закупки, ₸').copyWith(
                  errorText:
                      row.include &&
                              (InvoiceParser.number(row.price.text) == null ||
                                  InvoiceParser.number(row.price.text)! < 0)
                          ? 'Укажите цену от 0'
                          : null,
                ),
                onChanged: (_) => setState(() => _confirmed = false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Сумма строки',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            Flexible(
              child: Text(
                '${((InvoiceParser.number(row.quantity.text) ?? 0) * (InvoiceParser.number(row.price.text) ?? 0)).toStringAsFixed(2)} ₸',
                style: const TextStyle(
                  color: _green,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (row.source.total != null)
          Text(
            'В накладной: ${row.source.total!.toStringAsFixed(2)} ₸',
            style: const TextStyle(color: _muted, fontSize: 11),
          ),
        if (row.product != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Единица в каталоге: ${row.product!['measurement_unit'] ?? row.product!['unit'] ?? 'уточните в карточке товара'}',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ),
      ],
    ),
  );
}
