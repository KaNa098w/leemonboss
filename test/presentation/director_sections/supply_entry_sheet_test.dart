import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leemon_boss/presentation/director_sections/widgets/supply_entry_sheet.dart';

void main() {
  testWidgets(
    'entry choices fit narrow and landscape screens with large text',
    (tester) async {
      for (final size in [const Size(375, 667), const Size(667, 375)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(2),
              ),
              child: const Scaffold(body: SupplyEntrySheet()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.text('Добавить вручную'), 150);
        expect(tester.takeException(), isNull);
      }
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );

  testWidgets('gallery choice returns gallery mode', (tester) async {
    SupplyEntryMode? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await chooseSupplyEntryMode(context);
                  },
                  child: const Text('Открыть'),
                ),
              ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Фото из галереи'));
    await tester.pumpAndSettle();
    expect(result, SupplyEntryMode.gallery);
  });
}
