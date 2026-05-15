// lib/features/dashboard/formatters.dart

import 'package:intl/intl.dart';

// короткий формат денег: 54000 -> 54k, 12500 -> 12.5k, <1000 без k
String formatCurrencyShort(num value) {
  final abs = value.abs();
  if (abs >= 1000) {
    final v = value / 1000;
    final isInt = v == v.roundToDouble();
    final s = v.toStringAsFixed(isInt ? 0 : 1);
    return '${s}k';
  }
  return value.toStringAsFixed(0);
}

// 3232223 -> "3 232 223"
String formatWithSpaces(num value) {
  final isNegative = value < 0;
  final s = value.abs().round().toString();

  final buffer = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    final reverseIndex = s.length - i;
    buffer.write(s[i]);
    if (reverseIndex > 1 && reverseIndex % 3 == 1) {
      buffer.write(' ');
    }
  }

  final result = buffer.toString();
  return isNegative ? '-$result' : result;
}

String formatDateTime(DateTime value) {
  return DateFormat('dd.MM.yyyy, HH:mm').format(value.toLocal());
}

String formatChartAxisLabel(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    return value;
  }

  return DateFormat('d MMM', 'ru_RU').format(parsed.toLocal());
}

String formatChartTooltipLabel(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    return value;
  }

  return DateFormat('d MMMM yyyy', 'ru_RU').format(parsed.toLocal());
}

bool shouldShowChartAxisLabel({required int index, required int total}) {
  if (total <= 10) {
    return true;
  }

  final step =
      total <= 16
          ? 2
          : total <= 31
          ? 5
          : (total / 6).ceil();
  return index == 0 || index == total - 1 || index % step == 0;
}
