import 'dart:convert';
import 'dart:io';
import 'native_sample.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_ocr.dart';
import 'package:leemon_boss/features/invoice_scan/invoice_parser.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const sample = nativeSampleBase64;
  const expectedRows = int.fromEnvironment(
    'INVOICE_EXPECTED_ROWS',
    defaultValue: 4,
  );
  const rotation = int.fromEnvironment('INVOICE_ROTATION', defaultValue: 270);
  testWidgets('native offline OCR extracts the supplied invoice', (
    tester,
  ) async {
    final dir = await (await getTemporaryDirectory()).createTemp(
      'invoice_smoke_',
    );
    try {
      final file = await File(
        '${dir.path}/sample.jpg',
      ).writeAsBytes(base64Decode(sample));
      final words = await InvoiceOcr().recognizeWords(file.path, rotation);
      final result = InvoiceParser().parse(words);
      // Real OCR may flag obscured fields, but must preserve row count.
      expect(
        result.rows.length,
        expectedRows,
        reason: result.warnings.join('; '),
      );
      expect(result.rows.first.name, isNotEmpty);
      expect(
        result.rows.any((r) => r.quantity != null && r.price != null),
        isTrue,
      );
      // ignore: avoid_print
      print(
        'Native OCR: ${result.rows.length} rows; ${result.rows.where((r) => r.warning.isNotEmpty).length} rows need review; total ${result.documentTotal}',
      );
    } finally {
      await dir.delete(recursive: true);
    }
  }, skip: sample.isEmpty);
}
