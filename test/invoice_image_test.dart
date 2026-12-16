import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:leemon_boss/features/invoice_scan/invoice_image.dart';

void main() {
  test('long table rules are removed while short glyph strokes remain', () {
    final image = img.Image(width: 240, height: 200);
    img.fill(image, color: img.ColorRgb8(255, 255, 255));
    img.drawLine(
      image,
      x1: 10,
      y1: 100,
      x2: 230,
      y2: 100,
      color: img.ColorRgb8(0, 0, 0),
    );
    img.fillRect(
      image,
      x1: 40,
      y1: 40,
      x2: 48,
      y2: 58,
      color: img.ColorRgb8(0, 0, 0),
    );
    final output =
        img.decodeJpg(
          prepareInvoiceImage({
            'bytes': Uint8List.fromList(img.encodePng(image)),
            'rotation': 0,
            'removeLines': true,
          }),
        )!;
    expect(output.getPixel(120, 100).r, greaterThan(220));
    expect(output.getPixel(44, 48).r, lessThan(50));
  });
  test('rotation changes dimensions without modifying the input bytes', () {
    final image = img.Image(width: 100, height: 200);
    final bytes = Uint8List.fromList(img.encodePng(image));
    final original = Uint8List.fromList(bytes);
    final output =
        img.decodeJpg(
          prepareInvoiceImage({
            'bytes': bytes,
            'rotation': 270,
            'removeLines': false,
          }),
        )!;
    expect(output.width, 200);
    expect(output.height, 100);
    expect(bytes, original);
  });
}
