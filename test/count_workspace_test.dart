import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets('Count progress, discrepancy filter and zero entry at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 740);
      addTearDown(t.view.reset);
      Future<void> tap(Finder target) async {
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 't', userName: 'Staff'),
            ),
          );
          await t.pumpAndSettle();
          await tap(find.text('Тоолох').last);
          expect(find.text('0 / 3 тоолсон'), findsOneWidget);
          expect(
            find.text('Байршил / Лот'),
            width >= 850 ? findsOneWidget : findsNothing,
          );
          await tap(find.text('Cement'));
          await tap(find.text('Үлдэгдэлгүйг тэмдэглэх'));
          expect(
            t
                .widget<TextField>(
                  find.widgetWithText(TextField, 'Тоолсон тоо'),
                )
                .controller!
                .text,
            '0',
          );
          await tap(find.text('Хадгалаад үргэлжлүүлэх'));
          expect(find.text('1 / 3 тоолсон'), findsOneWidget);
          expect(find.text('33%'), findsOneWidget);
          await tap(find.byKey(const ValueKey('count-pending')));
          expect(find.text('Cement'), findsNothing);
          expect(find.text('Тоолоогүй · 2'), findsOneWidget);
          await tap(find.text('Bond'));
          await t.enterText(find.widgetWithText(TextField, 'Тоолсон тоо'), '4');
          await t.enterText(
            find.widgetWithText(TextField, 'Дуусах огноо'),
            '2031-05',
          );
          await t.pumpAndSettle();
          await tap(find.text('Хадгалаад үргэлжлүүлэх'));
          await tap(find.byKey(const ValueKey('count-different')));
          // Both a new quantity and a changed expiry need review.
          expect(find.text('Зөрүүтэй · 2'), findsOneWidget);
          expect(find.text('Cement'), findsOneWidget);
          expect(find.text('Bond'), findsOneWidget);
          expect(find.text('Primer'), findsNothing);
          await t.enterText(find.byType(TextField), 'CT-2');
          await t.pumpAndSettle();
          expect(find.text('Нэхэмжлэх № CT-2'), findsOneWidget);
          expect(find.text('2 / 3 тоолсон'), findsOneWidget);
          await tap(find.byTooltip('Хайлт арилгах'));
          await tap(find.byKey(const ValueKey('count-different')));
          await tap(find.byType(DropdownButton<String>));
          await tap(find.text('Shelf B').last);
          expect(find.text('0 / 1 тоолсон'), findsOneWidget);
          expect(find.text('Primer'), findsOneWidget);
          expect(find.text('Cement'), findsNothing);
          t.view.viewInsets = const FakeViewPadding(bottom: 300);
          await t.enterText(find.byType(TextField), 'Missing');
          await t.pumpAndSettle();
          expect(find.text('Барааны хүсэлт'), findsOneWidget);
          expect(t.takeException(), isNull);
          t.view.resetViewInsets();
          await t.pumpAndSettle();
          await tap(find.text('Зөрүү хянах'));
          expect(find.text('Бүх байршил · 2 мөр'), findsOneWidget);
          expect(find.text('Зөрүүтэй · 2'), findsOneWidget);
          expect(find.textContaining('Тоолсон 0 · Зөрүү -4'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          expect(req.method, 'GET');
          final path = req.url.path;
          final names = ['Cement', 'Bond', 'Primer'];
          final data = path.endsWith('/branch/ref')
              ? [
                  {'id': '2', 'name': 'Centech'},
                ]
              : path.endsWith('/get-available-stocks')
              ? [
                  for (var i = 0; i < 3; i++)
                    {
                      'branch_id': '2',
                      'id': i + 1,
                      'product_id': i + 1,
                      'product_name': names[i],
                      'quantity': 4,
                      'barcode': 'CT-BC-$i',
                      'invoice_number': 'CT-${i + 1}',
                      'warehouse_name': i < 2 ? 'Shelf A' : 'Shelf B',
                      'expiration_date': '2030-01-30',
                    },
                ]
              : [];
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
          );
        }),
      );
    });
  }
}
