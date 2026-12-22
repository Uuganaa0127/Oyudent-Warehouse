import 'dart:ui' show PointerDeviceKind;
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/receiving_variants.dart';

void main() {
  test('catalog variants are scoped, deduplicated and have visible labels', () {
    final variants = receivingVariants({
      'data': {
        'rows': [
          {'variant_id': 7, 'productId': 2, 'colorCode': 'A1', 'barcode': 789},
          {'id': 7, 'product_id': 2},
          {'id': 7, 'product_id': 3},
          {'product_variant_id': 8},
          {'sku': 'missing-id'},
        ],
      },
    }, productId: '2');
    expect(variants.map((v) => v['id']), ['7', '8']);
    expect(receivingVariantLabel(variants.first), 'A1 · 789');
    expect(receivingVariantLabel(variants.last), 'Хувилбар 8');
  });

  testWidgets(
    'receiving saves the selected variant and the scoped shelf placement',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 768);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map? saved;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: IncomingInvoicesPage(
                  apiToken: 'fixture',
                  initialBranchId: 'b',
                  onReload: () async {},
                  onStock: (_, _) => true,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          Future<void> tap(Finder target) async {
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
          }

          await tap(find.text('Орлого нэмэх').first);
          expect(find.text('Centech'), findsOneWidget);
          expect(find.text('Oyudent'), findsNothing);
          expect(find.text('Тавиурын дугаар'), findsOneWidget);
          await tap(find.text('Орлогын баримт хадгалах'));
          expect(find.text('Нэхэмжлэхийн дугаар оруулна уу.'), findsOneWidget);
          expect(saved, isNull);
          await tester.enterText(
            find.widgetWithText(TextField, 'Нэхэмжлэхийн дугаар'),
            '  CT-900  ',
          );
          Finder dropdown(String label) => find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is InputDecorator && w.decoration.labelText == label,
            ),
            matching: find.byType(DropdownButton<String>),
          );
          final search = find.widgetWithText(TextField, 'Бараа хайх');
          await tap(search);
          await tester.enterText(search, 'unmatched');
          await tester.pumpAndSettle();
          expect(find.text('Тохирох бараа олдсонгүй.'), findsOneWidget);
          await tester.enterText(search, 'ref-07 composite');
          await tester.pumpAndSettle();
          final result = find.widgetWithText(ListTile, 'Шүдний материал');
          await tester.ensureVisible(result);
          await tester.tap(result, kind: PointerDeviceKind.mouse);
          await tester.pumpAndSettle();
          expect(find.text('Шүдний материал'), findsOneWidget);
          tester.view.physicalSize = const Size(660, 720);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final quantity = find.widgetWithText(TextField, 'Тоо хэмжээ');
          final gross = find.widgetWithText(TextField, 'НӨАТ-тай үнэ');
          await tester.ensureVisible(gross);
          expect(
            tester.getRect(quantity).bottom,
            lessThanOrEqualTo(tester.getRect(gross).top),
          );
          await tap(find.byTooltip('Бараа солих'));
          await tester.enterText(search, 'шүдний');
          await tester.pumpAndSettle();
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(find.text('Хувилбар сонгох'), findsOneWidget);
          await tap(dropdown('Хувилбар / баркод'));
          await tap(find.text('A2 · 102').last);
          await tap(dropdown('Агуулах'));
          expect(find.text('Foreign warehouse'), findsNothing);
          await tap(find.text('Other store').last);
          await tap(dropdown('Тавиурын дугаар'));
          expect(find.text('CT-02'), findsNothing);
          await tap(find.text('Other-01').last);
          await tap(dropdown('Агуулах'));
          await tap(find.text('Shelf').last);
          expect(find.text('Оноогоогүй'), findsOneWidget);
          await tap(dropdown('Тавиурын дугаар'));
          expect(find.text('Other-01'), findsNothing);
          expect(find.text('OY-01'), findsNothing);
          await tap(find.text('CT-02').last);
          await tap(find.text('Орлогын баримт хадгалах'));
          expect(saved?['list'].single['product_variant_id'], 'v2');
          expect(saved?['list'].single['product_id'], 'p');
          expect(saved?['invoice_number'], 'CT-900');
          expect(saved?['branchId'], 'b');
          final line = saved?['list'].single['lines'].single;
          expect(line['warehouse_id'], 'w');
          expect(line['placements'], [
            {'location_id': '42', 'quantity': '1'},
          ]);
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          final path = request.url.path;
          dynamic data = [];
          if (path.endsWith('/product/list'))
            data = [
              {
                'id': 'p',
                'name': 'Composite',
                'mn_name': 'Шүдний материал',
                'refNumber': 'REF-07',
              },
              {'id': 'q', 'name': 'Composite B', 'code': 'REF-08'},
            ];
          if (path.endsWith('/branch/list'))
            data = [
              {'id': 'a', 'name': 'Oyudent'},
              {'id': 'b', 'name': 'Centech'},
            ];
          if (path.endsWith('/warehouse/locations')) {
            expect(request.url.queryParameters['branch_id'], 'b');
            data = {
              'warehouses': [
                {'id': 'w', 'name': 'Shelf', 'branch_id': 'b'},
                {'id': 'other', 'name': 'Other store'},
                {'id': 'a', 'name': 'Foreign warehouse', 'branch_id': 'a'},
              ],
              'locations': [
                {'id': 42, 'code': 'CT-02', 'warehouse_id': 'w'},
                {'id': 43, 'code': 'Other-01', 'warehouse_id': 'other'},
                {
                  'id': 44,
                  'code': 'OY-01',
                  'warehouse_id': 'w',
                  'branch_id': 'a',
                },
              ],
            };
          }
          if (path.endsWith('/product/p'))
            data = {
              'id': 'p',
              'variants': [
                {'variant_id': 'v1', 'colorCode': 'A1', 'barCode': 101},
                {'variant_id': 'v2', 'colorCode': 'A2', 'barCode': 102},
              ],
            };
          if (path.endsWith('/in-invoice/') && request.method == 'POST') {
            saved = jsonDecode(request.body);
            data = 'invoice';
          }
          return http.Response(
            jsonEncode({'data': data, 'status': 'success'}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
    },
  );
}
