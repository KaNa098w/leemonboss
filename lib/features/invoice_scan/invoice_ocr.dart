import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'invoice_image.dart';
import 'package:path_provider/path_provider.dart';
import 'invoice_parser.dart';

class InvoiceOcr {
  static const _channel = MethodChannel('leemon_boss/invoice_ocr');
  Future<ParsedInvoice> recognize(
    String path,
    int rotation, {
    ValueChanged<String>? onProgress,
  }) async => InvoiceParser().parseAlternatives(
    await _recognizeVariants(path, rotation, onProgress: onProgress),
  );

  Future<List<InvoiceWord>> recognizeWords(
    String path,
    int rotation, {
    int pageSegmentationMode = 11,
    ValueChanged<String>? onProgress,
  }) async =>
      (await _recognizeVariants(
        path,
        rotation,
        pageSegmentationMode: pageSegmentationMode,
        onProgress: onProgress,
      )).last;

  Future<List<List<InvoiceWord>>> _recognizeVariants(
    String path,
    int rotation, {
    int pageSegmentationMode = 11,
    ValueChanged<String>? onProgress,
  }) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      throw const FormatException('Сканирование доступно на Android и iPhone.');
    }
    final directory = await Directory(
      (await getTemporaryDirectory()).path,
    ).createTemp('invoice_');
    try {
      onProgress?.call('Выравниваем фото…');
      final input = await File(path).readAsBytes();
      final originalPath = '${directory.path}/original.jpg';
      final cleanPath = '${directory.path}/clean.jpg';
      await File(originalPath).writeAsBytes(
        await compute(prepareInvoiceImage, {
          'bytes': input,
          'rotation': rotation,
          'removeLines': false,
        }),
      );
      onProgress?.call('Читаем таблицу…');
      final original = await _readWords(originalPath, pageSegmentationMode);
      if (!Platform.isAndroid) return [original];
      onProgress?.call('Убираем линии таблицы…');
      final prepared = await compute(prepareInvoiceData, {
        'bytes': input,
        'rotation': rotation,
        'removeLines': true,
      });
      await File(cleanPath).writeAsBytes(prepared['bytes'] as List<int>);
      final cleaned = await _readWords(cleanPath, 11);
      final block = await _readWords(cleanPath, 6);
      onProgress?.call('Уточняем названия и количество…');
      final combined = [...original, ...cleaned, ...block];
      final columns = await _readColumns(
        original,
        combined,
        cleanPath,
        prepared,
      );
      final nameHeaders =
          columns
              .where(
                (w) => const [
                  'наименование',
                  'название',
                  'товар',
                ].contains(w.text.toLowerCase()),
              )
              .toList();
      final headers =
          nameHeaders.isEmpty
              ? <InvoiceWord>[]
              : columns
                  .where(
                    (w) =>
                        (w.y - nameHeaders.first.y).abs() < .026 &&
                        RegExp(
                          r'^(наименование|название|товар|кол.*|цен.*|сум.*|код|№|ед.*|eq.*|скидка|склад)$',
                          caseSensitive: false,
                        ).hasMatch(w.text),
                  )
                  .toList();
      List<InvoiceWord> withHeaders(List<InvoiceWord> words) {
        final names = headers.where(
          (w) => const [
            'наименование',
            'название',
            'товар',
          ].contains(w.text.toLowerCase()),
        );
        if (names.isEmpty) return words;
        final y = names.first.y;
        return [...headers, ...words.where((w) => w.y > y + .008)];
      }

      return [original, withHeaders(cleaned), withHeaders(block), columns];
    } finally {
      await directory.delete(recursive: true);
    }
  }

  Future<List<InvoiceWord>> _readColumns(
    List<InvoiceWord> original,
    List<InvoiceWord> cleaned,
    String cleanPath,
    Map<String, dynamic> prepared,
  ) async {
    final all = [...original, ...cleaned];
    final names =
        all.where((w) {
          final s = w.text.toLowerCase().replaceAll(
            RegExp(r'^[^а-яёa-z]+'),
            '',
          );
          return s.startsWith('наимен') ||
              s.startsWith('назван') ||
              s == 'товар';
        }).toList();
    if (names.isEmpty) return original;
    final detectedName = names.first;
    final name = InvoiceWord(
      'Наименование',
      detectedName.left,
      detectedName.top,
      detectedName.right,
      detectedName.bottom,
      detectedName.confidence,
    );
    final nearby = all.where((w) => (w.y - name.y).abs() < .026).toList();
    InvoiceWord? find(bool Function(String) test, {bool last = false}) {
      final found =
          nearby.where((w) => test(w.text.toLowerCase())).toList()
            ..sort((a, b) => a.x.compareTo(b.x));
      return found.isEmpty
          ? null
          : last
          ? found.last
          : found.first;
    }

    final qty = find((s) => s.startsWith('кол') || s.startsWith('kon'));
    final price = find((s) => s.startsWith('цен'), last: true);
    final sum = find((s) => s.startsWith('сум'), last: true);
    if (qty == null || price == null || sum == null) {
      return InvoiceParser().parse(cleaned).rows.length >
              InvoiceParser().parse(original).rows.length
          ? cleaned
          : original;
    }
    var code = find((s) => s == 'код');
    var index = find(
      (s) => RegExp(
        r'(№|^ne$|^no$)',
        caseSensitive: false,
      ).hasMatch(s.replaceAll(RegExp(r'[^a-zа-я№]'), '')),
    );
    var unit = find((s) => RegExp(r'^(ед|eq|eд|еd)').hasMatch(s));
    if (unit == null) {
      final units =
          all
              .where(
                (w) =>
                    w.top > name.bottom &&
                    w.x > qty.x &&
                    w.x < price.x &&
                    RegExp(
                      r'^(шт|шг|wr|кг|м)$',
                      caseSensitive: false,
                    ).hasMatch(w.text),
              )
              .toList();
      if (units.length >= 2) {
        final lefts = units.map((w) => w.left).toList()..sort();
        final rights = units.map((w) => w.right).toList()..sort();
        unit = InvoiceWord(
          'Ед',
          lefts[lefts.length ~/ 2],
          name.top,
          rights[rights.length ~/ 2],
          name.bottom,
          1,
        );
      }
    }
    // Long codes may be clearer than their heading. They are only a layout
    // anchor; they are never treated as a catalog barcode automatically.
    final codes =
        all
            .where(
              (w) =>
                  w.y > name.y + .02 &&
                  w.x < name.x &&
                  RegExp(r'^\d{8,14}$').hasMatch(w.text),
            )
            .toList();
    if (code == null && codes.length >= 3) {
      final first = codes.first;
      code = InvoiceWord(
        'Код',
        first.left,
        name.top,
        first.right,
        name.bottom,
        1,
      );
    }
    if (code != null && codes.length >= 3) {
      final lefts = codes.map((w) => w.left).toList()..sort();
      final rights = codes.map((w) => w.right).toList()..sort();
      code = InvoiceWord(
        'Код',
        lefts[lefts.length ~/ 2],
        name.top,
        rights[rights.length ~/ 2],
        name.bottom,
        1,
      );
    }
    if (index == null) {
      final ordinals =
          all
              .where(
                (w) =>
                    w.y > name.y + .02 &&
                    w.x < (code?.left ?? name.left) &&
                    RegExp(r'^\d{1,3}$').hasMatch(w.text),
              )
              .toList();
      if (ordinals.isNotEmpty) {
        final first = ordinals.first;
        index = InvoiceWord(
          '№',
          first.left,
          name.top,
          first.right,
          name.bottom,
          1,
        );
      } else if (code != null) {
        index = InvoiceWord(
          '№',
          (code.left - .05).clamp(0, 1),
          name.top,
          (code.left - .03).clamp(0, 1),
          name.bottom,
          1,
        );
      }
    }
    if (index == null) return cleaned;
    final header = <InvoiceWord>[
      InvoiceWord(
        '№',
        index.left,
        index.top,
        index.right,
        index.bottom,
        index.confidence,
      ),
      if (code != null) code,
      name,
      InvoiceWord(
        'Кол-во',
        qty.left,
        qty.top,
        qty.right,
        qty.bottom,
        qty.confidence,
      ),
      if (unit != null) unit,
      InvoiceWord(
        'Цена',
        price.left,
        price.top,
        price.right,
        price.bottom,
        price.confidence,
      ),
      InvoiceWord(
        'Сумма',
        sum.left,
        sum.top,
        sum.right,
        sum.bottom,
        sum.confidence,
      ),
    ];
    // Keep extra structural headings (discount / stock / list price).
    for (final w in nearby) {
      if (RegExp(
            r'^(скидка|склад|цена|сумма)$',
            caseSensitive: false,
          ).hasMatch(w.text) &&
          !header.any((h) => (h.x - w.x).abs() < .025)) {
        header.add(w);
      }
    }
    final headerBottoms = header.map((w) => w.bottom).toList()..sort();
    final top = headerBottoms[headerBottoms.length ~/ 2] + .006;
    final footers = all.where(
      (w) =>
          w.top > top &&
          (w.text.toLowerCase().startsWith('итого') ||
              w.text.toLowerCase().startsWith('всего') ||
              (w.text.toLowerCase() == 'на' &&
                  all.any(
                    (n) =>
                        n.text.toLowerCase().startsWith('сумму') &&
                        n.left > w.right &&
                        (n.y - w.y).abs() < .01,
                  ))),
    );
    final bottom =
        footers.isEmpty
            ? .95
            : footers.map((w) => w.top).reduce((a, b) => a < b ? a : b) - .002;
    final nameLeft = code != null ? code.right + .004 : index.right + .012;
    final nameRight =
        (unit != null && unit.x < qty.x ? unit.left : qty.left) - .006;
    final regions = <Map<String, dynamic>>[
      {'left': nameLeft, 'right': nameRight, 'top': top, 'bottom': bottom},
      {
        'left': qty.left - .008,
        'right':
            (unit != null && unit.x > qty.x ? unit.left : price.left) - .005,
        'top': top,
        'bottom': bottom,
        'numeric': true,
      },
      {
        'left': price.left - .008,
        'right':
            header
                .where((w) => w.x > price.x + .015)
                .map((w) => w.left)
                .reduce((a, b) => a < b ? a : b) -
            .008,
        'top': top,
        'bottom': bottom,
        'numeric': true,
      },
      {
        'left': sum.left - .008,
        'right':
            header.where((w) => w.x > sum.x + .02).isEmpty
                ? .96
                : header
                        .where((w) => w.x > sum.x + .02)
                        .map((w) => w.left)
                        .reduce((a, b) => a < b ? a : b) -
                    .008,
        'top': top,
        'bottom': bottom,
        'numeric': true,
      },
      {
        'left': index.left - .008,
        'right': index.right + .012,
        'top': top,
        'bottom': bottom,
        'numeric': true,
      },
      if (code != null)
        {
          'left': code.left - .01,
          'right': code.right + .002,
          'top': top,
          'bottom': bottom,
          'numeric': true,
        },
    ];
    final verticals = (prepared['verticalRules'] as List).cast<double>();
    final centers = <double>[
      name.x,
      qty.x,
      price.x,
      sum.x,
      index.x,
      if (code != null) code.x,
    ];
    for (var i = 0; i < regions.length; i++) {
      if (i >= centers.length) break;
      final lefts = verticals.where((x) => x < centers[i] - .008).toList();
      final rights = verticals.where((x) => x > centers[i] + .008).toList();
      if (lefts.isNotEmpty &&
          rights.isNotEmpty &&
          rights.first - lefts.last < .5) {
        regions[i]['left'] = lefts.last + .003;
        regions[i]['right'] = rights.first - .003;
      }
    }
    final rules =
        (prepared['horizontalRules'] as List)
            .cast<double>()
            .where((y) => y > name.bottom - .005 && y < bottom + .005)
            .toList();
    final rowRanges = <List<double>>[];
    for (var i = 0; i + 1 < rules.length; i++) {
      if (rules[i + 1] - rules[i] > .007 && rules[i + 1] - rules[i] < .12) {
        rowRanges.add([rules[i] + .003, rules[i + 1] - .003]);
      }
    }
    // Complete physical grid rows keep wrapped names together even when a code,
    // ordinal or quantity was not recognized in the first page pass.
    if (rowRanges.length >= 4 && rowRanges.length <= 150) {
      final cells = <Map<String, dynamic>>[];
      for (final range in rowRanges) {
        for (final region in regions) {
          cells.add({
            ...region,
            'top': range[0],
            'bottom': range[1],
            'numeric': false,
          });
        }
      }
      final cellWords = await _readWords(cleanPath, 6, regions: cells);
      return [
        ...header,
        ...original.where((w) => w.top >= bottom),
        ...cellWords.where(
          (w) =>
              w.x < (regions[4]['left'] as double) ||
              w.x >= (regions[4]['right'] as double),
        ),
        for (var i = 0; i < rowRanges.length; i++)
          _gridAnchor(i, rowRanges[i], cellWords, regions, index),
      ];
    }
    final columns = await _readWords(cleanPath, 6, regions: regions);
    final merged = <InvoiceWord>[
      ...header,
      ...original.where(
        (w) =>
            w.top >= top &&
            !regions.any(
              (r) =>
                  w.x >= (r['left'] as double) &&
                  w.x < (r['right'] as double) &&
                  w.y < bottom,
            ),
      ),
      ...columns,
    ];
    final layout = InvoiceParser().parse(merged);
    if (layout.rows.isEmpty) return merged;
    final textHeights =
        all
            .where(
              (w) =>
                  w.top >= top &&
                  w.top < bottom &&
                  RegExp(r'\d').hasMatch(w.text) &&
                  w.bottom - w.top < .025,
            )
            .map((w) => w.bottom - w.top)
            .toList()
          ..sort();
    final height =
        textHeights.isEmpty ? .01 : textHeights[textHeights.length ~/ 2];
    final numericRegions =
        regions
            .where(
              (r) =>
                  r['numeric'] == true &&
                  (r['left'] as double) > nameRight - .01,
            )
            .toList();
    final cells = <Map<String, dynamic>>[];
    for (var i = 0; i < layout.rows.length; i++) {
      final row = layout.rows[i];
      final gapBefore =
          i == 0 ? .1 : row.position - layout.rows[i - 1].position;
      final gapAfter =
          i + 1 == layout.rows.length
              ? .1
              : layout.rows[i + 1].position - row.position;
      final half = (height * .8).clamp(
        .003,
        (gapBefore < gapAfter ? gapBefore : gapAfter) * .45,
      );
      for (final region in numericRegions) {
        cells.add({
          ...region,
          'top': (row.position - half).clamp(top, bottom),
          'bottom': (row.position + half).clamp(top, bottom),
          'numeric': false,
        });
      }
    }
    final refined = await _readWords(cleanPath, 7, regions: cells);
    return [
      ...merged.where(
        (w) =>
            !numericRegions.any(
              (r) =>
                  w.x >= (r['left'] as double) &&
                  w.x < (r['right'] as double) &&
                  w.top >= top &&
                  w.top < bottom,
            ),
      ),
      ...refined,
    ];
  }

  InvoiceWord _gridAnchor(
    int indexNumber,
    List<double> range,
    List<InvoiceWord> words,
    List<Map<String, dynamic>> regions,
    InvoiceWord index,
  ) {
    final anchors =
        words
            .where(
              (w) =>
                  w.y >= range[0] &&
                  w.y <= range[1] &&
                  RegExp(r'^\d+$').hasMatch(w.text) &&
                  [
                    regions[1],
                    regions[4],
                    if (regions.length > 5) regions[5],
                  ].any(
                    (r) =>
                        w.x >= (r['left'] as double) &&
                        w.x < (r['right'] as double),
                  ),
            )
            .toList();
    final y =
        anchors.isEmpty
            ? (range[0] + range[1]) / 2
            : anchors.map((w) => w.y).reduce((a, b) => a < b ? a : b);
    return InvoiceWord(
      '${indexNumber + 1}',
      index.left,
      y - .002,
      index.right,
      y + .002,
      1,
    );
  }

  Future<List<InvoiceWord>> _readWords(
    String path,
    int mode, {
    List<Map<String, dynamic>>? regions,
  }) async {
    final data = await _channel.invokeListMethod<dynamic>('recognize', {
      'path': path,
      'psm': mode,
      if (regions != null) 'regions': regions,
    });
    return (data ?? []).map((j) => InvoiceWord.fromJson(j as Map)).toList();
  }
}
