import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Prepare a private temporary copy; the original photograph remains intact.
Uint8List prepareInvoiceImage(Map<String, dynamic> args) =>
    prepareInvoiceData(args)['bytes'] as Uint8List;

Map<String, dynamic> prepareInvoiceData(Map<String, dynamic> args) {
  final horizontalRules = <double>[];
  final verticalRules = <double>[];
  var image = img.decodeImage(args['bytes'] as Uint8List);
  if (image == null) {
    throw const FormatException('Не удалось открыть изображение');
  }
  image = img.bakeOrientation(image);
  final rotation = args['rotation'] as int;
  if (rotation != 0) image = img.copyRotate(image, angle: rotation);
  if (image.width > 4096 || image.height > 4096) {
    image =
        image.width > image.height
            ? img.copyResize(image, width: 4096)
            : img.copyResize(image, height: 4096);
  }
  image = _deskew(image);
  if (image.width > 4096 || image.height > 4096) {
    image =
        image.width > image.height
            ? img.copyResize(image, width: 4096)
            : img.copyResize(image, height: 4096);
  }
  if (args['removeLines'] == true) {
    image = img.grayscale(image);
    final width = image.width, height = image.height;
    final dark = Uint8List(width * height);
    final mask = Uint8List(width * height);
    // Local mean threshold keeps shaded paper white rather than relying on a
    // global cutoff dominated by the dark desk or newly removed rules.
    final stride = width + 1;
    final integral = Uint32List((width + 1) * (height + 1));
    for (var y = 0; y < height; y++) {
      var sum = 0;
      for (var x = 0; x < width; x++) {
        sum += image.getPixel(x, y).r.toInt();
        integral[(y + 1) * stride + x + 1] = integral[y * stride + x + 1] + sum;
      }
    }
    const radius = 20;
    for (var y = 0; y < height; y++) {
      final top = (y - radius).clamp(0, height),
          bottom = (y + radius + 1).clamp(0, height);
      for (var x = 0; x < width; x++) {
        final left = (x - radius).clamp(0, width),
            right = (x + radius + 1).clamp(0, width);
        final sum =
            integral[bottom * stride + right] -
            integral[top * stride + right] -
            integral[bottom * stride + left] +
            integral[top * stride + left];
        final mean = sum / ((bottom - top) * (right - left));
        if (image.getPixel(x, y).r < mean - 12) dark[y * width + x] = 1;
      }
    }
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final color = dark[y * width + x] == 1 ? 0 : 255;
        image.setPixelRgb(x, y, color, color, color);
      }
    }
    // Long continuous rules connect otherwise separate table cells in Tesseract.
    // Glyph strokes are much shorter than these conservative thresholds.
    final minHorizontal = (width * .18).round().clamp(160, 1200);
    final minVertical = (height * .035).round().clamp(70, 150);
    final horizontalInk = Uint8List(width * height);
    final verticalInk = Uint8List(width * height);
    for (var x = 0; x < width; x++) {
      var count = 0;
      for (var y = -2; y < height; y++) {
        if (y + 2 < height) count += dark[(y + 2) * width + x];
        if (y - 3 >= 0) count -= dark[(y - 3) * width + x];
        if (y >= 0 && count > 0) horizontalInk[y * width + x] = 1;
      }
    }
    for (var y = 0; y < height; y++) {
      var count = 0;
      for (var x = -2; x < width; x++) {
        if (x + 2 < width) count += dark[y * width + x + 2];
        if (x - 3 >= 0) count -= dark[y * width + x - 3];
        if (x >= 0 && count > 0) verticalInk[y * width + x] = 1;
      }
    }
    for (var y = 0; y < height; y++) {
      var start = -1;
      for (var x = 0; x <= width; x++) {
        if (x < width && horizontalInk[y * width + x] == 1) {
          start = start < 0 ? x : start;
        } else if (start >= 0) {
          if (x - start >= minHorizontal) {
            for (var xx = start; xx < x; xx++) {
              mask[y * width + xx] = 1;
            }
          }
          start = -1;
        }
      }
    }
    for (var x = 0; x < width; x++) {
      var start = -1;
      for (var y = 0; y <= height; y++) {
        if (y < height && verticalInk[y * width + x] == 1) {
          start = start < 0 ? y : start;
        } else if (start >= 0) {
          if (y - start >= minVertical) {
            for (var yy = start; yy < y; yy++) {
              mask[yy * width + x] = 1;
            }
          }
          start = -1;
        }
      }
    }
    List<double> ruleCenters(List<int> counts, double minimum) {
      final centers = <double>[];
      var start = -1;
      for (var i = 0; i <= counts.length; i++) {
        if (i < counts.length && counts[i] > minimum) {
          if (start < 0) start = i;
        } else if (start >= 0) {
          centers.add((start + i - 1) / 2 / counts.length);
          start = -1;
        }
      }
      return centers;
    }

    final rowCounts = List<int>.filled(height, 0),
        columnCounts = List<int>.filled(width, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (mask[y * width + x] == 1) {
          rowCounts[y]++;
          columnCounts[x]++;
        }
      }
    }
    horizontalRules.addAll(ruleCenters(rowCounts, width * .25));
    verticalRules.addAll(ruleCenters(columnCounts, height * .18));
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (mask[y * width + x] == 1) {
          for (var dy = -1; dy <= 1; dy++) {
            for (var dx = -1; dx <= 1; dx++) {
              if (x + dx >= 0 &&
                  x + dx < width &&
                  y + dy >= 0 &&
                  y + dy < height) {
                image.setPixelRgb(x + dx, y + dy, 255, 255, 255);
              }
            }
          }
        }
      }
    }
  }
  return {
    'bytes': Uint8List.fromList(img.encodeJpg(image, quality: 95)),
    'horizontalRules': horizontalRules,
    'verticalRules': verticalRules,
  };
}

// Estimate the direction of printed lines on a small locally thresholded copy.
// Uniform shadows and the desk are excluded by the local contrast threshold.
img.Image _deskew(img.Image source) {
  final small = img.grayscale(img.copyResize(source, width: 900));
  final w = small.width, h = small.height;
  final points = <math.Point<int>>[];
  final integral = Uint32List((w + 1) * (h + 1));
  final stride = w + 1;
  for (var y = 0; y < h; y++) {
    var sum = 0;
    for (var x = 0; x < w; x++) {
      sum += small.getPixel(x, y).r.toInt();
      integral[(y + 1) * stride + x + 1] = integral[y * stride + x + 1] + sum;
    }
  }
  for (var y = (h * .12).round(); y < h * .9; y++) {
    for (var x = (w * .09).round(); x < w * .91; x += 2) {
      final l = (x - 10).clamp(0, w), r = (x + 11).clamp(0, w);
      final t = (y - 10).clamp(0, h), b = (y + 11).clamp(0, h);
      final mean =
          (integral[b * stride + r] -
              integral[t * stride + r] -
              integral[b * stride + l] +
              integral[t * stride + l]) /
          ((r - l) * (b - t));
      if (small.getPixel(x, y).r < mean - 18) points.add(math.Point(x, y));
    }
  }
  var bestScore = 0.0, bestAngle = 0.0;
  for (var step = -24; step <= 24; step++) {
    final angle = step / 8;
    final slope = math.tan(angle * math.pi / 180);
    final bins = List<int>.filled(h + 120, 0);
    for (final p in points) {
      final y = (p.y - slope * (p.x - w / 2)).round() + 60;
      if (y >= 0 && y < bins.length) bins[y]++;
    }
    bins.sort((a, b) => b.compareTo(a));
    final score = bins
        .take(30)
        .fold<double>(0, (sum, count) => sum + count * count);
    if (score > bestScore) {
      bestScore = score;
      bestAngle = angle;
    }
  }
  if (bestAngle.abs() < .15) return source;
  source.backgroundColor = img.ColorRgb8(255, 255, 255);
  return img.copyRotate(
    source,
    angle: -bestAngle,
    interpolation: img.Interpolation.linear,
  );
}
