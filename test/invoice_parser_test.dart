import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_parser.dart';

ParsedInvoice sample(int i) => InvoiceParser().parse(
  (jsonDecode(
            File('test/fixtures/invoice_ocr/sample$i.json').readAsStringSync(),
          )
          as List)
      .map((j) => InvoiceWord.fromJson(j))
      .toList(),
);

void main() {
  test('locale numbers preserve decimals and reject ambiguous values', () {
    expect(InvoiceParser.number('1 341,00'), 1341);
    expect(InvoiceParser.number('8,70'), 8.7);
    expect(
      InvoiceParser.money('402,00 2'),
      isNull,
    ); // Reject a stock digit merged into a monetary cell.
    expect(InvoiceParser.number('V520,00'), isNull);
    expect(InvoiceParser.number('1,2 100м'), isNull);
    expect(InvoiceParser.number('NaN'), isNull);
  });
  test('Alash: units precede quantity; pack sizes stay inside names', () {
    final r = sample(1);
    expect(r.rows.length, 8);
    expect(r.rows[0].quantity, 10);
    expect(r.rows[0].price, 250);
    expect(r.rows[3].quantity, 144);
    expect(r.rows[3].name, contains('(144шт)'));
    expect(
      r.rows[4].quantity,
      isNull,
    ); // Tick obscures this digit; never guess.
    expect(r.rows[4].warning, isNotEmpty);
    expect(r.documentTotal, 56360);
  });
  test('Megastroy: alternate column order and decimal price', () {
    final r = sample(2);
    expect(r.rows.length, 4);
    expect(r.rows[1].quantity, 2000);
    expect(r.rows[1].price, 8.7);
    expect(r.rows.last.total, 5500); // Footer total must not be appended.
    expect(r.documentTotal, 39820);
  });
  test('Ansarfix: wrapped names, codes, list price and discounted price', () {
    final r = sample(3);
    expect(r.rows.length, 10);
    expect(r.rows.first.code, '2900000001978');
    expect(r.rows.first.name, contains('RED 55'));
    expect(r.rows[4].quantity, 10);
    expect(r.rows[4].price, 75);
    expect(r.rows[8].total, 1250);
    expect(r.documentTotal, 22950);
    expect(r.warnings.any((w) => w.contains('не совпадают')), isFalse);
  });
  test('Yunusov: final sums exclude stock column and include discount', () {
    final r = sample(4);
    expect(r.rows.length, 20);
    expect(r.rows.first.total, 3618);
    expect(r.rows.first.price, 361.8);
    expect(r.rows.first.warning, contains('рассчитана'));
    expect(r.rows[15].price, 2300);
    expect(r.rows.last.total, 2349);
    expect(r.documentTotal, 81202);
  });
  test('20-row invoice keeps rows when individual code cells are missing', () {
    final words =
        (jsonDecode(
                  File(
                    'test/fixtures/invoice_ocr/sample4.json',
                  ).readAsStringSync(),
                )
                as List)
            .map((j) => InvoiceWord.fromJson(j))
            .toList();
    var codeIndex = 0;
    final damaged =
        words.where((w) {
          if (RegExp(r'^\d{10,14}$').hasMatch(w.text))
            return codeIndex++ % 3 != 1;
          return true;
        }).toList();
    final result = InvoiceParser().parse(damaged);
    expect(result.rows.length, 20);
    expect(result.rows.last.total, 2349);
  });
  test('the word на inside a product does not end the table', () {
    final words =
        (jsonDecode(
                  File(
                    'test/fixtures/invoice_ocr/sample4.json',
                  ).readAsStringSync(),
                )
                as List)
            .map((j) => InvoiceWord.fromJson(j))
            .toList();
    final product = words.firstWhere((w) => w.text.contains('SONNE'));
    words.add(
      InvoiceWord(
        'на',
        product.left,
        product.top,
        product.right,
        product.bottom,
        1,
      ),
    );
    expect(InvoiceParser().parse(words).rows.length, 20);
  });
  test('dense table with 60 products preserves every name and quantity', () {
    InvoiceWord word(String text, double left, double right, double y) =>
        InvoiceWord(text, left, y - .0035, right, y + .0035, 1);
    final words = [
      word('№', .09, .11, .05),
      word('Товар', .2, .4, .05),
      word('Количество', .55, .61, .05),
      word('Цена', .7, .75, .05),
      word('Сумма', .82, .88, .05),
      for (var i = 0; i < 60; i++) ...[
        word('${i + 1}', .09, .11, .08 + i * .013),
        word('Товар ${i + 1}', .18, .48, .08 + i * .013),
        word('2', .57, .59, .08 + i * .013),
        word('3,00', .7, .75, .08 + i * .013),
        word('6,00', .82, .88, .08 + i * .013),
      ],
      word('Итого', .7, .75, .9),
      word('360,00', .82, .88, .9),
    ];
    final result = InvoiceParser().parse(words);
    expect(result.rows.length, 60);
    expect(
      result.rows.map((r) => r.name),
      List.generate(60, (i) => 'Товар ${i + 1}'),
    );
    expect(result.rows.every((r) => r.quantity == 2 && r.price == 3), isTrue);
    expect(result.documentTotal, 360);
  });
  test(
    'multiple reads recover evidence without calculating missing quantity',
    () {
      final words =
          (jsonDecode(
                    File(
                      'test/fixtures/invoice_ocr/sample2.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .map((j) => InvoiceWord.fromJson(j))
              .toList();
      final missing =
          words
              .where((w) => !(w.text == '2000' && w.x > .45 && w.x < .6))
              .toList();
      final recovered = InvoiceParser().parseAlternatives([missing, words]);
      expect(recovered.rows.length, 4);
      expect(recovered.rows[1].quantity, 2000);
      expect(recovered.rows[1].price, 8.7);
      final unread = InvoiceParser().parseAlternatives([missing, missing]);
      expect(unread.rows[1].quantity, isNull);
    },
  );
  test(
    'unsupported image text yields actionable error without invented rows',
    () {
      final r = InvoiceParser().parse([
        const InvoiceWord('Hello', .1, .1, .2, .2, 1),
      ]);
      expect(r.rows, isEmpty);
      expect(r.warnings, isNotEmpty);
    },
  );
  test(
    'Android mixed-script headings and recovered quantities preserve all rows',
    () {
      final words =
          (jsonDecode(
                    File(
                      'test/fixtures/invoice_ocr/sample_android2.json',
                    ).readAsStringSync(),
                  )
                  as List)
              .map((j) => InvoiceWord.fromJson(j))
              .toList();
      final r = InvoiceParser().parse(words);
      expect(r.rows.length, 4);
      expect(r.rows.map((r) => r.quantity).toList(), [24, 2000, 24, 10]);
      expect(r.rows.map((r) => r.price).toList(), [320, 8.7, 385, 550]);
      expect(r.rows[2].total, isNull);
      expect(r.rows.last.warning, contains('не совпадает'));
      expect(r.documentTotal, 39820);
    },
  );
}
