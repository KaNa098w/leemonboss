import 'package:flutter/material.dart';

Widget classicDatePickerThemeBuilder(BuildContext context, Widget? child) {
  final theme = Theme.of(context);
  const primary = Color(0xFF111111);
  const surface = Color(0xFFFFFFFF);
  const rangeFill = Color(0xFFEDEDED);

  return Theme(
    data: theme.copyWith(
      visualDensity: VisualDensity.compact,
      colorScheme: theme.colorScheme.copyWith(
        primary: primary,
        onPrimary: Colors.white,
        secondary: primary,
        surface: surface,
        onSurface: const Color(0xFF202124),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: surface,
        headerBackgroundColor: primary,
        headerForegroundColor: Colors.white,
        rangePickerBackgroundColor: surface,
        rangePickerHeaderBackgroundColor: primary,
        rangePickerHeaderForegroundColor: Colors.white,
        rangeSelectionBackgroundColor: rangeFill,
        rangeSelectionOverlayColor: WidgetStateProperty.all(
          primary.withValues(alpha: 0.08),
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return null;
        }),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return null;
        }),
        todayBackgroundColor: WidgetStateProperty.all(Colors.transparent),
        todayForegroundColor: WidgetStateProperty.all(primary),
        dayStyle: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        weekdayStyle: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12,
          color: const Color(0xFF5F6368),
          fontWeight: FontWeight.w700,
        ),
        todayBorder: const BorderSide(color: primary, width: 1.2),
        dayShape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        rangePickerShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    ),
    child: child ?? const SizedBox.shrink(),
  );
}
