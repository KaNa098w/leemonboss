const int minProductBarcodeLength = 6;
const int maxProductBarcodeLength = 14;

/// Accepts common retail barcodes (UPC-E, EAN-8, UPC-A, EAN-13,
/// GTIN-14) as well as numeric internal product codes in the same range.
bool isSupportedProductBarcode(String value) {
  final code = value.trim();
  return code.length >= minProductBarcodeLength &&
      code.length <= maxProductBarcodeLength &&
      RegExp(r'^\d+$').hasMatch(code);
}
