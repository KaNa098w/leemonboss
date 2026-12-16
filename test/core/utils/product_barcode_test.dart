import 'package:flutter_test/flutter_test.dart';
import 'package:leemon_boss/core/utils/product_barcode.dart';

void main() {
  group('isSupportedProductBarcode', () {
    test('accepts short, EAN, UPC and GTIN length numeric codes', () {
      expect(isSupportedProductBarcode('123456'), isTrue);
      expect(isSupportedProductBarcode('1234567'), isTrue);
      expect(isSupportedProductBarcode('12345678'), isTrue);
      expect(isSupportedProductBarcode('123456789012'), isTrue);
      expect(isSupportedProductBarcode('1234567890123'), isTrue);
      expect(isSupportedProductBarcode('12345678901234'), isTrue);
    });

    test('rejects codes outside the supported range and non-digits', () {
      expect(isSupportedProductBarcode('12345'), isFalse);
      expect(isSupportedProductBarcode('123456789012345'), isFalse);
      expect(isSupportedProductBarcode('12345A7'), isFalse);
    });

    test('ignores surrounding whitespace', () {
      expect(isSupportedProductBarcode(' 1234567 '), isTrue);
    });
  });
}
