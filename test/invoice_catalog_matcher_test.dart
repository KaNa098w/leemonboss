import 'package:flutter_test/flutter_test.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_catalog_matcher.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_quantity.dart';

void main() {
  test('whole normalized name selects the existing product ID', () {
    final result = matchInvoiceProductByName(
      name: '  ПОДВОДКА  SONNE 60 см ',
      candidates: [
        {'id': 71, 'name': 'Подводка SONNE 60 см'},
        {'id': 72, 'name': 'Подводка SONNE 80 см'},
      ],
      excludedIds: {},
    );
    expect(result.kind, InvoiceCatalogMatchKind.matched);
    expect(invoiceProductId(result.product!), '71');
  });
  test('similar names, other sizes and missing names never auto-select', () {
    for (final name in ['Подводка SONNE 60 см', '']) {
      expect(
        matchInvoiceProductByName(
          name: name,
          candidates: [
            {'id': 72, 'name': 'Подводка SONNE 80 см'},
          ],
          excludedIds: {},
        ).kind,
        InvoiceCatalogMatchKind.notFound,
      );
    }
  });
  test(
    'duplicate catalog names remain ambiguous even if one is already selected',
    () {
      final result = matchInvoiceProductByName(
        name: 'Валик',
        candidates: [
          {'id': 'a', 'name': 'Валик'},
          {'id': 'b', 'name': 'ВАЛИК'},
        ],
        excludedIds: {'a'},
      );
      expect(result.kind, InvoiceCatalogMatchKind.ambiguous);
    },
  );
  test('previously selected ID cannot be used twice', () {
    expect(
      matchInvoiceProductByName(
        name: 'Валик',
        candidates: [
          {'id': 'a', 'name': 'Валик'},
        ],
        excludedIds: {'a'},
      ).kind,
      InvoiceCatalogMatchKind.alreadySelected,
    );
  });
  test('repeated API record for the same ID is one product', () {
    expect(
      matchInvoiceProductByName(
        name: 'Валик',
        candidates: [
          {'id': 'a', 'name': 'Валик'},
          {'product_id': 'a', 'name': 'Валик'},
        ],
        excludedIds: {},
      ).kind,
      InvoiceCatalogMatchKind.matched,
    );
  });
  test('missing catalog ID cannot auto-select', () {
    expect(
      matchInvoiceProductByName(
        name: 'Валик',
        candidates: [
          {'name': 'Валик'},
        ],
        excludedIds: {},
      ).kind,
      InvoiceCatalogMatchKind.ambiguous,
    );
  });
  test(
    'whole quantities display without decimal suffix; fractions require correction',
    () {
      expect(formatInvoiceQuantity(25.0), '25');
      expect(formatInvoiceQuantity(2000.0), '2000');
      expect(formatInvoiceQuantity(2.5), '');
      expect(isWholeInvoiceQuantity(2.5), isFalse);
      expect(isWholeInvoiceQuantity(0), isFalse);
      expect(isWholeInvoiceQuantity(double.nan), isFalse);
    },
  );
}
