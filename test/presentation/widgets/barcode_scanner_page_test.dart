import 'package:flutter_test/flutter_test.dart';
import 'package:leemon_boss/presentation/widgets/barcode_scanner_page.dart';

void main() {
  group('normalizeScannedBarcode', () {
    test('keeps numeric codes longer than 14 digits unchanged', () {
      expect(normalizeScannedBarcode('012345678901234'), '012345678901234');
    });

    test('removes one leading zero from a 14 digit numeric code', () {
      expect(normalizeScannedBarcode('01234567890123'), '1234567890123');
    });

    test('keeps codes with 13 or fewer digits unchanged', () {
      expect(normalizeScannedBarcode('0123456789012'), '0123456789012');
    });

    test('keeps long numeric codes without a leading zero unchanged', () {
      expect(normalizeScannedBarcode('123456789012345'), '123456789012345');
    });

    test('does not alter non-numeric scanner values', () {
      expect(normalizeScannedBarcode('0ABC123456789012'), '0ABC123456789012');
    });
  });
}
