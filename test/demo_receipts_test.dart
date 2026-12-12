import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'Demo receipts update stock and history without API at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 740);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Future<void> tap(String text) async {
          if (find.text(text).evaluate().isEmpty && width < 980) {
            await tester.tap(find.byTooltip('Цэс'));
            await tester.pumpAndSettle();
          }
          final target = find.text(text).last;
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        var calls = 0;
        await http.runWithClient(
          () async {
            await tester.pumpWidget(const OyudentWarehouseApp());
            await tester.pumpAndSettle();
            await tap('Агуулахын жишээ үзэх');
            await tap('Орлого');
            await tap('Орлого нэмэх');
            final qty = find.byKey(const ValueKey('L-A201'));
            await tester.enterText(qty, '-3');
            await tester.pumpAndSettle();
            expect(
              tester
                  .widget<FilledButton>(
                    find.widgetWithText(FilledButton, 'Шалгах'),
                  )
                  .onPressed,
              isNull,
            );
            await tester.enterText(qty, '5');
            await tester.enterText(find.byType(TextField).first, 'L-A202');
            await tester.pumpAndSettle();
            await tester.enterText(find.byKey(const ValueKey('L-A202')), '2');
            await tester.pumpAndSettle();
            await tap('Шалгах');
            expect(find.text('2 мөр · 7 ш'), findsOneWidget);
            await tap('Орлого хадгалах');
            await tap('EX-IN-9');
            expect(find.text('12 → 17 ш'), findsOneWidget);
            expect(find.text('4 → 6 ш'), findsOneWidget);
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField).first, 'L-A201');
            await tester.pumpAndSettle();
            await tap('Уян композит A2');
            expect(find.text('17'), findsWidgets);
            await tap('Хаах');
            await tester.pumpAndSettle();
            await tap('Барааны хөдөлгөөн');
            expect(find.textContaining('EX-IN-9'), findsNWidgets(2));
            expect(tester.takeException(), isNull);
          },
          () => MockClient((req) async {
            calls++;
            return http.Response('', 500);
          }),
        );
        expect(calls, 0);
      },
    );
  }
}
