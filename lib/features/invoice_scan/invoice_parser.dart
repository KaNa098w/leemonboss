import 'dart:math' as math;

class InvoiceWord {
  const InvoiceWord(
    this.text,
    this.left,
    this.top,
    this.right,
    this.bottom,
    this.confidence,
  );
  factory InvoiceWord.fromJson(Map<dynamic, dynamic> j) => InvoiceWord(
    j['text'] as String,
    (j['left'] as num).toDouble(),
    (j['top'] as num).toDouble(),
    (j['right'] as num).toDouble(),
    (j['bottom'] as num).toDouble(),
    (j['confidence'] as num?)?.toDouble() ?? 0,
  );
  final String text;
  final double left, top, right, bottom, confidence;
  double get x => (left + right) / 2;
  double get y => (top + bottom) / 2;
}

class InvoiceRow {
  InvoiceRow({
    required this.name,
    this.code = '',
    this.unit = '',
    this.quantity,
    this.price,
    this.total,
    this.warning = '',
    this.position = 0,
    this.nameConfidence = 0,
    this.ordinal,
  });
  final String name, code, unit, warning;
  final double? quantity, price, total;
  final double position, nameConfidence;
  final int? ordinal;
}

class ParsedInvoice {
  ParsedInvoice(
    this.rows,
    this.warnings,
    this.rawText, {
    this.documentTotal,
    this.expectedRowCount,
  });
  final double? documentTotal;
  final int? expectedRowCount;
  final List<InvoiceRow> rows;
  final List<String> warnings;
  final String rawText;
}

/// Layout-based parser: numbers embedded in names never become quantities.
class InvoiceParser {
  static double? number(String value) {
    final s = value.replaceAll(RegExp(r'[\s\u00a0]'), '').replaceAll(',', '.');
    if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(s)) return null;
    final n = double.tryParse(s);
    return n != null && n.isFinite ? n : null;
  }

  static double? money(String value) {
    if (RegExp(r'\d{2,}\s+\d{1,2}([,.]|$)').hasMatch(value.trim())) return null;
    final compact = value
        .replaceAll(RegExp(r'[\s\u00a0]'), '')
        .replaceAll(',', '.');
    if (!RegExp(r'^-?\d+(\.\d{1,2})?$').hasMatch(compact)) return null;
    return number(compact);
  }

  /// Align independent OCR passes by the physical row, then accept only
  /// numbers actually read by OCR. Arithmetic is a check, not a source of qty.
  ParsedInvoice parseAlternatives(List<List<InvoiceWord>> variants) {
    final results =
        variants.map(parse).where((r) => r.rows.isNotEmpty).toList();
    if (results.isEmpty) return parse(variants.first);
    if (results.length == 1) return results.single;
    final detailed = results.last;
    double score(ParsedInvoice r) =>
        r.rows.length * 100 -
        (r.expectedRowCount == null
            ? 0
            : (r.rows.length - r.expectedRowCount!).abs() * 1000) +
        r.rows.fold<double>(
          0,
          (s, row) =>
              s +
              (row.quantity != null ? 3 : 0) +
              (row.price != null ? 3 : 0) +
              (row.total != null ? 3 : 0) +
              (row.warning.isEmpty ? 8 : 0) +
              row.nameConfidence,
        );
    results.sort((a, b) => score(b).compareTo(score(a)));
    final base = results.first;
    final merged = <InvoiceRow>[];
    for (var i = 0; i < base.rows.length; i++) {
      final row = base.rows[i];
      final distances =
          <double>[
            if (i > 0) row.position - base.rows[i - 1].position,
            if (i + 1 < base.rows.length)
              base.rows[i + 1].position - row.position,
          ].where((d) => d > 0).toList();
      final tolerance =
          distances.isEmpty ? .012 : distances.reduce(math.min) * .45;
      final candidates = <InvoiceRow>[row];
      for (final result in results.skip(1)) {
        final same =
            result.rows
                .where((r) => (r.position - row.position).abs() <= tolerance)
                .toList()
              ..sort(
                (a, b) => (a.position - row.position).abs().compareTo(
                  (b.position - row.position).abs(),
                ),
              );
        if (same.isNotEmpty) candidates.add(same.first);
      }
      if (detailed.rows.length == base.rows.length) {
        final preferred =
            candidates.where((r) => detailed.rows.contains(r)).toList();
        if (preferred.isNotEmpty) {
          candidates.remove(preferred.first);
          candidates.insert(0, preferred.first);
        }
      }
      final named = [...candidates]
        ..sort((a, b) => b.nameConfidence.compareTo(a.nameConfidence));
      final quantities =
          candidates
              .map((r) => r.quantity)
              .whereType<double>()
              .where((n) => n > 0)
              .toSet();
      final prices =
          candidates
              .map((r) => r.price)
              .whereType<double>()
              .where((n) => n >= 0)
              .toSet();
      final totals =
          candidates
              .map((r) => r.total)
              .whereType<double>()
              .where((n) => n >= 0)
              .toSet();
      double? q = row.quantity, p = row.price, total = row.total;
      var consistent = false;
      search:
      for (final candidateQ in quantities) {
        for (final candidateP in prices) {
          for (final candidateTotal in totals) {
            if ((candidateQ * candidateP - candidateTotal).abs() <=
                math.max(.02, candidateQ * .005)) {
              q = candidateQ;
              p = candidateP;
              total = candidateTotal;
              consistent = true;
              break search;
            }
          }
        }
      }
      q ??= quantities.isEmpty ? null : quantities.first;
      p ??= prices.isEmpty ? null : prices.first;
      total ??= totals.isEmpty ? null : totals.first;
      final changed = q != row.quantity || p != row.price || total != row.total;
      merged.add(
        InvoiceRow(
          name:
              detailed.rows.length == base.rows.length &&
                      detailed.rows.contains(candidates.first)
                  ? candidates.first.name
                  : named.first.name,
          nameConfidence: named.first.nameConfidence,
          position: row.position,
          ordinal: row.ordinal,
          code: row.code,
          unit: row.unit,
          quantity: q,
          price: p,
          total: total,
          warning:
              consistent
                  ? (changed
                      ? 'Числа уточнены повторным чтением. Сверьте по фото.'
                      : row.warning)
                  : 'Не удалось подтвердить числа по сумме строки. Проверьте по фото.',
        ),
      );
    }
    final documentTotals =
        results.map((r) => r.documentTotal).whereType<double>().toList();
    final documentTotal = documentTotals.isEmpty ? null : documentTotals.first;
    final warnings =
        base.warnings
            .where((w) => !w.startsWith('Суммы распознанных'))
            .toList();
    if (documentTotal != null &&
        (merged.any((r) => r.total == null) ||
            (merged.fold<double>(0, (s, r) => s + (r.total ?? 0)) -
                        documentTotal)
                    .abs() >
                .05)) {
      warnings.insert(
        0,
        'Суммы распознанных строк не совпадают с итогом документа. Проверьте пропуски и числа.',
      );
    }
    return ParsedInvoice(
      merged,
      warnings,
      base.rawText,
      documentTotal: documentTotal,
      expectedRowCount: base.expectedRowCount,
    );
  }

  ParsedInvoice parse(List<InvoiceWord> input) {
    final words =
        input.where((w) => w.text.trim().isNotEmpty).toList()
          ..sort((a, b) => a.y.compareTo(b.y));
    final raw = words.map((w) => w.text).join(' ');
    InvoiceWord? find(bool Function(String) test) {
      for (final w in words) {
        if (test(w.text.toLowerCase().replaceAll(RegExp(r'^[^a-zа-яё№]+'), '')))
          return w;
      }
      return null;
    }

    final name = find(
      (s) => s.startsWith('наимен') || s.startsWith('назван') || s == 'товар',
    );
    if (name == null) {
      return ParsedInvoice([], [
        'Не найден заголовок таблицы. Переснимите документ крупнее.',
      ], raw);
    }
    String heading(String s) {
      s = s.toLowerCase().replaceAll(RegExp(r'^[^a-zа-яё№]+|[.:,]$'), '');
      if (s.startsWith('наимен')) return 'наименование';
      if (s.startsWith('назван')) return 'название';
      if (s.startsWith('kon')) return 'кол-во';
      if (s == 'kon-' || s == 'kon-bo' || s == 'кол-во' || s == 'кол-') {
        return 'кол-во';
      }
      if (s == 'eq' || s == 'ед' || s.startsWith('ед.')) return 'ед';
      if (s == 'ne' || s == 'no' || s.startsWith('№') || s.startsWith('nº')) {
        return '№';
      }
      return s;
    }

    bool isColumn(String s) => RegExp(
      r'^(наименование|название|товар|код|кол.*|ед\.?|цена|сумма|скидка|склад|nº|№|п\..*)$',
      caseSensitive: false,
    ).hasMatch(heading(s));
    final header =
        words
            .where((w) => (w.y - name.y).abs() < .022 && isColumn(w.text))
            .toList();
    InvoiceWord? column(bool Function(String) test, {bool last = false}) {
      final list =
          header.where((w) => test(heading(w.text))).toList()
            ..sort((a, b) => a.x.compareTo(b.x));
      return list.isEmpty
          ? null
          : last
          ? list.last
          : list.first;
    }

    final qty = column((s) => s.startsWith('кол'));
    final price = column((s) => s == 'цена', last: true);
    final sum = column((s) => s == 'сумма', last: true);
    final code = column((s) => s == 'код');
    final unit = column((s) => s.startsWith('ед'));
    final index = column((s) => s == '№' || s == 'nº');
    final discount = column((s) => s.startsWith('скидк')) != null;
    if (qty == null || price == null || sum == null || index == null) {
      return ParsedInvoice([], [
        'Не удалось определить колонки количества, цены, суммы и номера строки.',
      ], raw);
    }
    // Deskew coordinates using the table header, preserving each cell's position.
    final mx = header.map((w) => w.x).reduce((a, b) => a + b) / header.length;
    final my = header.map((w) => w.y).reduce((a, b) => a + b) / header.length;
    final denominator = header.fold<double>(
      0,
      (v, w) => v + (w.x - mx) * (w.x - mx),
    );
    final slope =
        denominator == 0
            ? 0.0
            : header.fold<double>(0, (v, w) => v + (w.x - mx) * (w.y - my)) /
                denominator;
    double y(InvoiceWord w) => w.y - slope * (w.x - mx);
    final start = header.map(y).reduce(math.max) + .008;
    final footers = words.where(
      (w) =>
          y(w) > start &&
          (w.text.toLowerCase().startsWith('итого') ||
              w.text.toLowerCase().startsWith('всего') ||
              w.text.toLowerCase() == 'скидка:' ||
              (w.text.toLowerCase() == 'на' &&
                  words.any(
                    (next) =>
                        next.text.toLowerCase().startsWith('сумм') &&
                        next.left > w.right &&
                        (y(next) - y(w)).abs() < .008,
                  ))),
    );
    final end = footers.isEmpty ? 1.0 : footers.map(y).reduce(math.min) - .004;
    final body = words.where((w) => y(w) >= start && y(w) < end).toList();
    final rows = <InvoiceRow>[];
    final warnings = <String>[];
    final heights =
        body.map((w) => w.bottom - w.top).where((h) => h > 0).toList()..sort();
    final lineHeight = heights.isEmpty ? .01 : heights[heights.length ~/ 2];
    final qRight =
        unit != null && unit.x > qty.x ? unit.left - .002 : price.left - .008;
    // Each column can lose individual cells. Recover rows from all independent
    // columns rather than abandoning fallback columns after one code was read.
    final sources = [
      if (code != null)
        body
            .where(
              (w) =>
                  (w.x - code.x).abs() < .065 &&
                  RegExp(r'^[0-9:.,]{6,}$').hasMatch(w.text),
            )
            .toList(),
      if (unit != null)
        body
            .where(
              (w) =>
                  (w.x - unit.x).abs() < .035 &&
                  RegExp(
                    r'^(шт|шг|шг\.|м|кг|л)\.?$',
                    caseSensitive: false,
                  ).hasMatch(w.text),
            )
            .toList(),
      body
          .where(
            (w) =>
                (w.x - index.x).abs() < .025 &&
                RegExp(r'^\d{1,3}$').hasMatch(w.text),
          )
          .toList(),
      body
          .where(
            (w) =>
                w.x >= qty.left - .008 &&
                w.x < qRight &&
                number(w.text) != null,
          )
          .toList(),
    ];
    double rowY(InvoiceWord anchor) {
      final candidates =
          body
              .where(
                (w) =>
                    w.x >= qty.left - .006 &&
                    w.x <
                        (unit != null && unit.x > qty.x
                            ? unit.left - .002
                            : price.left - .008) &&
                    number(w.text) != null &&
                    (y(w) - y(anchor)).abs() < lineHeight * 1.2,
              )
              .toList();
      if (candidates.isEmpty) return y(anchor);
      candidates.sort(
        (a, b) => (y(a) - y(anchor)).abs().compareTo((y(b) - y(anchor)).abs()),
      );
      return math.min(y(anchor), y(candidates.first));
    }

    final anchors = <InvoiceWord>[];
    for (final source in sources) {
      if (anchors.isEmpty) {
        anchors.addAll(source);
        continue;
      }
      for (final candidate in source) {
        if (!anchors.any(
          (existing) =>
              (rowY(existing) - rowY(candidate)).abs() < lineHeight * .85,
        )) {
          anchors.add(candidate);
        }
      }
    }
    anchors.sort((a, b) => rowY(a).compareTo(rowY(b)));
    final rowPositions = anchors.map(rowY).toList();
    for (var i = 0; i < anchors.length; i++) {
      final upper = i == 0 ? start : rowPositions[i] - lineHeight * .75;
      final lower =
          i + 1 < anchors.length
              ? rowPositions[i + 1] - lineHeight * .75
              : math.min(end, rowPositions[i] + lineHeight * 3);
      final row = words.where((w) => y(w) >= upper && y(w) < lower).toList();
      String cell(double left, double right) {
        final selected = row.where((w) => w.x >= left && w.x < right).toList();
        selected.sort(
          (a, b) =>
              (y(a) - y(b)).abs() < lineHeight * .55
                  ? a.x.compareTo(b.x)
                  : y(a).compareTo(y(b)),
        );
        return selected.map((w) => w.text).join(' ').trim();
      }

      String numericCell(double left, double right) {
        final selected = row.where((w) => w.x >= left && w.x < right).toList();
        if (selected.isEmpty) return '';
        selected.sort(
          (a, b) => (y(a) - rowPositions[i]).abs().compareTo(
            (y(b) - rowPositions[i]).abs(),
          ),
        );
        final baseline = y(selected.first);
        final line =
            selected
                .where((w) => (y(w) - baseline).abs() < lineHeight * .65)
                .toList()
              ..sort((a, b) => a.x.compareTo(b.x));
        return line
            .where((w) => RegExp(r'[0-9]').hasMatch(w.text))
            .map(
              (w) =>
                  w.text.replaceAll(RegExp(r'^[“”\"|\[\]]+|[!|\[\]{}]+$'), ''),
            )
            .join(' ');
      }

      final qtyLeft = qty.left - .006;
      final nameLeft = code == null ? index.right + .02 : code.right + .01;
      final nameRight =
          unit != null && unit.x < qty.x ? unit.left - .008 : qtyLeft;
      final qRight =
          unit != null && unit.x > qty.x ? unit.left - .002 : price.left - .008;
      final pLeft = price.left - .008;
      final nextAfterPrice =
          header.where((w) => w.x > price.x + .015).toList()
            ..sort((a, b) => a.x.compareTo(b.x));
      final pRight =
          nextAfterPrice.isEmpty
              ? sum.left - .008
              : nextAfterPrice.first.left - .008;
      final sLeft = sum.left - .008;
      final afterSum =
          header.where((w) => w.x > sum.x + .015).toList()
            ..sort((a, b) => a.x.compareTo(b.x));
      final sRight = afterSum.isEmpty ? 1.0 : afterSum.first.left - .008;
      final n =
          cell(
            nameLeft,
            nameRight,
          ).replaceAll(RegExp(r'^[|_—–\s]+|[|_\s]+$'), '').trim();
      final qText =
          numericCell(qtyLeft, qRight)
              .replaceAll(RegExp(r'^[✓✔VvLгГ\s]+'), '')
              .replaceAll(RegExp(r'(шт|кг|м|л)\.?$', caseSensitive: false), '')
              .trim();
      final q = number(qText);
      var p = money(numericCell(pLeft, pRight));
      final total = money(numericCell(sLeft, sRight));
      var warning = '';
      if (q != null && q > 0 && total != null && total >= 0 && p == null) {
        p = total / q;
        warning =
            'Цена не прочитана и рассчитана из суммы строки. Проверьте по фото.';
      }
      if (q == null || q <= 0 || p == null || p < 0 || total == null) {
        warning = 'Не все числовые поля прочитаны — проверьте по фото.';
      } else if ((q * p - total).abs() > math.max(.02, q * .005)) {
        if (discount && total >= 0 && total <= q * p) {
          p = total / q;
          warning =
              'Цена рассчитана из суммы после скидки. Проверьте округление.';
        } else {
          warning =
              'Количество × цена не совпадает с суммой. Проверьте строку.';
        }
      }
      if (n.isNotEmpty) {
        rows.add(
          InvoiceRow(
            name: n,
            position: rowPositions[i],
            ordinal: int.tryParse(
              numericCell(index.left - .01, index.right + .015),
            ),
            nameConfidence:
                row
                    .where((w) => w.x >= nameLeft && w.x < nameRight)
                    .fold<double>(
                      0,
                      (s, w) => s + w.confidence * w.text.length,
                    ) /
                math.max(
                  1,
                  row
                      .where((w) => w.x >= nameLeft && w.x < nameRight)
                      .fold<int>(0, (s, w) => s + w.text.length),
                ),
            code: code == null ? '' : cell((index.x + code.x) / 2, nameLeft),
            unit: unit == null ? '' : cell(unit.left - .008, unit.right + .02),
            quantity: q,
            price: p,
            total: total,
            warning: warning,
          ),
        );
      }
    }
    if (rows.isEmpty) {
      warnings.add(
        'Не найдены товарные строки. Попробуйте повернуть фото или переснять.',
      );
    }
    final ordinals =
        body
            .where((w) => (w.x - index.x).abs() < .025 && w.text.length < 4)
            .map((w) => int.tryParse(w.text))
            .whereType<int>()
            .toList();
    final countLabel =
        words
            .where((w) => w.text.toLowerCase().startsWith('наименований'))
            .toList();
    final printedCounts =
        countLabel
            .expand(
              (label) => words.where(
                (w) =>
                    w.left >= label.right &&
                    w.left < label.right + .08 &&
                    (y(w) - y(label)).abs() < lineHeight &&
                    RegExp(r'^\d{1,3}[,.]?$').hasMatch(w.text),
              ),
            )
            .map((w) => int.tryParse(w.text.replaceAll(RegExp(r'[,\.]'), '')))
            .whereType<int>()
            .toList();
    final credibleOrdinals = ordinals.where(
      (n) => ordinals.contains(n - 1) || ordinals.contains(n + 1),
    );
    final expectedCount =
        printedCounts.isNotEmpty
            ? printedCounts.first
            : credibleOrdinals.fold<int>(0, math.max);
    if (expectedCount > rows.length ||
        printedCounts.any((count) => count != rows.length)) {
      warnings.add(
        'В документе найдено $expectedCount строк, распознано ${rows.length}. Сверьте пропуски по фото.',
      );
    }
    if (rows.isEmpty) return ParsedInvoice(rows, warnings, raw);
    final totals =
        body
            .where(
              (w) =>
                  w.x >= sum.left - .008 &&
                  y(w) > rowPositions.last + lineHeight * 1.0 &&
                  number(w.text) != null,
            )
            .toList();
    // Footer total may be outside the body (e.g. following "Итого").
    final footerNumbers =
        words
            .where(
              (w) =>
                  w.x >= sum.left - .008 &&
                  y(w) > rowPositions.last + lineHeight * 1.0 &&
                  number(w.text) != null &&
                  y(w) < end + .06,
            )
            .toList();
    totals.addAll(footerNumbers.where((w) => !totals.contains(w)));
    double? documentTotal;
    if (totals.isNotEmpty) {
      totals.sort((a, b) => y(a).compareTo(y(b)));
      final totalLabels =
          words
              .where(
                (w) =>
                    y(w) > rowPositions.last &&
                    (w.text.toLowerCase().startsWith('итого') ||
                        w.text.toLowerCase() == 'всего:'),
              )
              .toList();
      final targetY =
          totalLabels.isEmpty ? y(totals.first) : y(totalLabels.first);
      totals.sort(
        (a, b) => (y(a) - targetY).abs().compareTo((y(b) - targetY).abs()),
      );
      final firstY = y(totals.first);
      final line =
          totals.where((w) => (y(w) - firstY).abs() < lineHeight * .65).toList()
            ..sort((a, b) => a.x.compareTo(b.x));
      documentTotal = money(line.map((w) => w.text).join(' '));
    }
    // The printed summary can be far to the left of the monetary column.
    // Read an explicitly labelled "на сумму" independently of table alignment.
    final amountLabels = words.where(
      (w) => w.text.toLowerCase().startsWith('сумму') && y(w) >= end,
    );
    for (final label in amountLabels) {
      final amounts =
          words
              .where(
                (w) =>
                    w.left >= label.right &&
                    w.left < label.right + .2 &&
                    (y(w) - y(label)).abs() < lineHeight * .8 &&
                    RegExp(r'^[0-9\s,.]+$').hasMatch(w.text),
              )
              .toList()
            ..sort((a, b) => a.x.compareTo(b.x));
      if (amounts.isNotEmpty) {
        final printed = money(amounts.map((w) => w.text).join(' '));
        if (printed != null) {
          documentTotal = printed;
          break;
        }
      }
    }
    if (documentTotal != null) {
      final rowTotal = rows.fold<double>(0, (s, r) => s + (r.total ?? 0));
      if (rows.any((r) => r.total == null) ||
          (rowTotal - documentTotal).abs() > .05) {
        warnings.add(
          'Суммы распознанных строк не совпадают с итогом документа. Проверьте пропуски и числа.',
        );
      }
    }
    warnings.add(
      'Сверьте все строки и итог с оригиналом. Рукописные исправления OCR может не прочитать.',
    );
    return ParsedInvoice(
      rows,
      warnings,
      raw,
      documentTotal: documentTotal,
      expectedRowCount: expectedCount > 0 ? expectedCount : null,
    );
  }
}
