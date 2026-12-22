import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/oyudent_api.dart';

const _branches = [
  {'id': 'A', 'name': 'Oyudent'},
  {'id': 'B', 'name': 'Centech'},
];

http.Response _data(Object data) => http.Response.bytes(
  utf8.encode(jsonEncode({'data': data})),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets(
    'Count includes all variants and only submits unique branch stock IDs',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 900);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final submitted = <dynamic>[];
      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Future<void> search(String term) async {
        await t.enterText(find.byType(TextField), term);
        await t.pumpAndSettle();
      }

      Future<void> record(String term, String amount) async {
        await search(term);
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        await t.enterText(
          find.widgetWithText(TextField, 'Тоолсон тоо'),
          amount,
        );
        await tap(find.text('Хадгалаад үргэлжлүүлэх'));
      }

      Future<void> branch(String name) async {
        await t.pageBack();
        await t.pumpAndSettle();
        await tap(find.byType(DropdownButton<String>).first);
        await tap(find.text(name).last);
        await tap(find.text('Тоолох').last);
      }

      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'test', userName: 'Tester'),
            ),
          );
          await t.pumpAndSettle();
          await tap(find.text('Тоолох').last);
          // 16 balances, one extra variant, a branch item and a shared reference.
          expect(find.text('0 / 19 тоолсон'), findsOneWidget);
          await search('V-BLUE');
          expect(
            find.textContaining('Үлдэгдэлтэй холбогдоогүй'),
            findsOneWidget,
          );
          expect(find.textContaining('A-001'), findsNothing);
          await search('V-RED');
          expect(find.text('Нэхэмжлэх № A-001'), findsOneWidget);
          expect(find.textContaining('Зөвхөн CSV'), findsNothing);
          await search('Foreign');
          expect(find.text('Бараа олдсонгүй.'), findsOneWidget);
          await search('Shared');
          expect(find.text('Shared catalog'), findsOneWidget);
          expect(find.textContaining('B-999'), findsNothing);
          await record('V-BLUE', '2');
          await record('A-014', '3'); // Duplicate stock ID
          await record('A-013', '1'); // Missing stock ID
          await record('A-016', '4'); // Zero quantity, valid ID
          expect(find.text('4 / 19 тоолсон'), findsOneWidget);
          await tap(find.byTooltip('Тооллогын шүүлт'));
          await tap(find.text('Тоолсон').last);
          expect(find.text('Тоолсон · 4'), findsOneWidget);
          await tap(find.text('Зөрүү хянах'));
          expect(find.textContaining('Админд илгээх 1 мөр'), findsOneWidget);
          await tap(find.text('Батлуулахаар илгээх'));
          expect(submitted.single['stock_id'], 'A16');
          expect(submitted.single['expected'], 0);
          expect(submitted.single['counted'], 4);
          expect(find.textContaining('Админд илгээх 0 мөр'), findsOneWidget);

          await branch('Centech');
          expect(find.text('0 / 2 тоолсон'), findsOneWidget);
          expect(find.text('Нэхэмжлэх № B-999'), findsOneWidget);
          expect(find.text('Shared catalog'), findsOneWidget);
          expect(find.textContaining('A-001'), findsNothing);
          await branch('Oyudent');
          expect(find.text('3 / 19 тоолсон'), findsOneWidget);
          expect(find.text('Бүгд · 19'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          final path = req.url.path;
          if (req.method == 'POST') {
            expect(path, endsWith('/warehouse/counts'));
            expect(req.url.queryParameters['branch_id'], 'A');
            submitted.addAll(jsonDecode(utf8.decode(req.bodyBytes)) as List);
            return _data({'id': 1});
          }
          if (path.endsWith('/branch/ref')) return _data(_branches);
          if (path.endsWith('/product/list'))
            return _data([
              {
                'id': 1,
                'branch_id': 'A',
                'name': 'Color',
                'variants': [
                  {'id': 1, 'barCode': 'V-RED'},
                  {'id': 2, 'barCode': 'V-BLUE'},
                  {'id': 3, 'branch_id': 'B', 'barCode': 'Foreign'},
                ],
              },
              {'id': 17, 'name': 'Shared catalog', 'invoice_number': 'B-999'},
              {'id': 18, 'branch_id': 'A', 'name': 'Branch reference'},
              {'id': 19, 'branch_id': 'B', 'name': 'Foreign item'},
            ]);
          if (path.endsWith('/get-available-stocks'))
            return _data([
              for (var i = 1; i <= 16; i++)
                {
                  if (i != 13) 'stock_id': i == 15 ? 'A14' : 'A$i',
                  'branch_id': 'A',
                  'product_id': i,
                  'product_name': 'Lot $i',
                  if (i == 1) 'barcode': 'V-RED',
                  'quantity': i == 16 ? 0 : i,
                  'unit_cost': 5,
                  'invoice_number': 'A-${i.toString().padLeft(3, '0')}',
                },
              {
                'stock_id': 'A16',
                'branch_id': 'B',
                'product_id': 19,
                'product_name': 'Foreign item',
                'quantity': 8,
                'unit_cost': 4,
                'invoice_number': 'B-999',
              },
            ]);
          return _data([]);
        }),
      );
    },
  );

  testWidgets(
    'Unscoped warehouse ownership and invoice lookup follow a branch change',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 812);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final api = OyudentApi('fixture');
      Future<void> open(String branch) async {
        await t.pumpWidget(
          MaterialApp(
            home: ShelfPage(
              api: api,
              embedded: true,
              branch: branch,
              branches: _branches,
              stock: [
                for (final id in ['A', 'B'])
                  {'branch_id': id, 'id': 'same', 'invoice_number': '$id-INV'},
              ],
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await open('A');
          expect(find.text('Store A'), findsOneWidget);
          expect(find.text('Store B'), findsNothing);
          expect(find.text('Нэхэмжлэх № A-INV'), findsOneWidget);
          expect(find.text('Stock B'), findsNothing);
          await t.tap(find.text('Store A'));
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField), 'A-INV');
          await t.pumpAndSettle();
          await t.tap(find.text('Түүх · 1'));
          await t.pumpAndSettle();
          await open('B');
          expect(find.text('Store B'), findsOneWidget);
          expect(find.text('Store A'), findsNothing);
          expect(find.text('Stock B'), findsOneWidget);
          expect(find.textContaining('A-INV'), findsNothing);
          expect(find.text('Нэхэмжлэх № B-INV'), findsOneWidget);
          expect(
            t.widget<TextField>(find.byType(TextField)).controller!.text,
            isEmpty,
          );
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          expect(req.method, 'GET');
          expect(req.url.path, endsWith('/warehouse/locations'));
          expect(req.url.queryParameters['branch_id'], anyOf('A', 'B'));
          return _data({
            'warehouses': [
              for (final id in ['A', 'B']) {'id': id, 'name': 'Store $id'},
            ],
            'locations': [
              for (final id in ['A', 'B'])
                {'id': 's$id', 'warehouseId': id, 'code': 'S$id'},
            ],
            'rows': [
              for (final id in ['A', 'B'])
                {
                  'branchId': id,
                  'warehouseId': id,
                  'locationId': 's$id',
                  'quantity': 3,
                  'productName': 'Stock $id',
                  'stockId': 'same',
                },
            ],
            'history': [
              for (final id in ['A', 'B'])
                {
                  'branchId': id,
                  'warehouseId': id,
                  'product': 'History $id',
                  'id': 'same',
                },
            ],
          });
        }),
      );
    },
  );
}
