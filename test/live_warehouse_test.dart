import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  testWidgets('Login only offers the authenticated warehouse', (t) async {
    await t.pumpWidget(const OyudentWarehouseApp());
    await t.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.textContaining('жишээ'), findsNothing);
  });
  if (!const bool.fromEnvironment('WAREHOUSE_SERVER')) {
    testWidgets(
      'Browser connection check sends no credentials and accepts an empty 401 only as reachability',
      (t) async {
        var calls = 0;
        await http.runWithClient(
          () async {
            await t.pumpWidget(const OyudentWarehouseApp());
            await t.pumpAndSettle();
            for (final result in [
              'Oyudent API холбогдлоо',
              'HTTP 503',
              'Хөтчөөс Oyudent API руу',
            ]) {
              await t.tap(find.text('Холболт шалгах'));
              await t.pumpAndSettle();
              expect(find.textContaining(result), findsOneWidget);
              expect(find.byType(LoginPage), findsOneWidget);
            }
          },
          () => MockClient((request) async {
            expect(request.method, 'GET');
            expect(
              request.url.toString(),
              'https://api.oyudent.com/admin/api/v1/admin-user/info',
            );
            expect(request.headers['Authorization'] ?? '', isEmpty);
            expect(request.body, isEmpty);
            calls++;
            if (calls == 3) throw http.ClientException('offline');
            return http.Response('', calls == 1 ? 401 : 503);
          }),
        );
        expect(calls, 3);
      },
    );
  }
  for (final width in [360.0, 1280.0]) {
    testWidgets('Branch cost, direct count and invoice drill-down at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 740);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pumpAndSettle();
      }

      Future<void> back() async {
        await t.pageBack();
        await t.pumpAndSettle();
      }

      final requested = <String>[];
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'fixture', userName: 'user'),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('₮2,400'), findsOneWidget);
          expect(find.text('1 мөрийн өртөг дутуу'), findsOneWidget);
          await tap('Тооллого');
          expect(find.text('0 / 3 тоолсон'), findsOneWidget);
          await tap('Тавиурын тооллого');
          expect(find.text('Shelf resin'), findsOneWidget);
          expect(find.text('Тоолох'), findsOneWidget);
          await back();
          expect(find.text('0 / 3 тоолсон'), findsOneWidget);
          await back();
          await t.tap(find.byKey(const ValueKey('compare-branches')));
          await t.pumpAndSettle();
          expect(find.text('₮2,400'), findsOneWidget);
          expect(find.text('₮8,000'), findsOneWidget);
          await tap('Шилжүүлэг');
          expect(find.text('TRA-1'), findsOneWidget);
          await tap('TRA-1');
          expect(find.text('Flow'), findsOneWidget);
          expect(find.text('Ceramic'), findsOneWidget);
          expect(find.textContaining('₮1,100'), findsOneWidget);
          await back();
          await back();
          await t.tap(find.byType(DropdownButton<String>).first);
          await t.pumpAndSettle();
          await tap('Centech');
          expect(find.text('₮8,000'), findsOneWidget);
          expect(find.text('₮2,400'), findsNothing);
          await tap('Available');
          expect(find.textContaining('INV-2'), findsWidgets);
          expect(find.textContaining('INV-X'), findsNothing);
          await tap('Хаах');
          await tap('Нэхэмжлэх');
          expect(find.text('INV-X'), findsNothing);
          await tap('INV-2');
          expect(find.text('Received'), findsOneWidget);
          expect(find.text('10 ш'), findsOneWidget);
          expect(find.textContaining('LOT-33'), findsOneWidget);
          expect(find.textContaining('₮20,000'), findsOneWidget);
          expect(find.text('Foreign'), findsNothing);
          await back();
          await t.tap(find.byType(DropdownButton<bool>));
          await t.pumpAndSettle();
          await tap('Зарлагын баримт');
          await tap('OUT-1');
          expect(find.text('Sold'), findsOneWidget);
          expect(find.text('3 ш'), findsOneWidget);
          expect(requested.every((s) => s.startsWith('GET ')), isTrue);
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          expect(req.headers['Authorization'], 'Bearer fixture');
          final path = req.url.path;
          requested.add('${req.method} $path');
          final params = req.url.queryParameters;
          final a = params['branch_id'] == 'A';
          Object data = [];
          if (path.endsWith('/warehouse/locations')) {
            expect(params['branch_id'], 'A');
            data = {
              'warehouses': [
                {'id': 'w', 'name': 'Main'},
              ],
              'locations': [
                {'id': 'l', 'warehouse_id': 'w', 'code': 'A-01'},
              ],
              'rows': [
                {
                  'warehouse_id': 'w',
                  'stock_id': 's',
                  'warehouse': 'Main',
                  'location_id': 'l',
                  'product': 'Shelf resin',
                  'qty': '3',
                  'code': 'A-01',
                },
              ],
              'history': [],
            };
          }
          if (path.endsWith('/branch/ref'))
            data = [
              {'id': 'A', 'name': 'Oyudent'},
              {'id': 'B', 'name': 'Centech'},
            ];
          if (path.endsWith('/get-available-stocks'))
            data = a
                ? [
                    {
                      'id': 'costed',
                      'product_name': 'Costed',
                      'product_id': 2,
                      'quantity': 2,
                      'unit_cost': 1000,
                      'unit_price': 9999,
                    },
                    {
                      'product_name': 'Matched',
                      'product_id': 3,
                      'quantity': 4,
                      'stock_id': 89,
                      'in_invoice_id': 'rec3',
                    },
                    {
                      'id': 'unknown',
                      'product_name': 'Unknown',
                      'product_id': 4,
                      'quantity': 5,
                      'unit_price': 8888,
                    },
                  ]
                : [
                    {
                      'product_id': 5,
                      'product_name': 'Available',
                      'quantity': 4,
                      'unit_cost': 2000,
                      'in_invoice_id': 'inv2',
                    },
                  ];
          if (path.endsWith('/stock-detail/list')) {
            if (params['in_invoice_id'] == null) {
              expect(params['branch_id'], 'A');
              data = [
                {
                  'id': 89,
                  'product_id': 3,
                  'unit_cost': '100',
                  'branch_id': 'A',
                  'in_invoice_id': 'rec3',
                },
                {
                  'id': 89,
                  'product_id': 3,
                  'unit_cost': 777,
                  'branch_id': 'B',
                  'in_invoice_id': 'rec3',
                },
              ];
            } else {
              expect(params['in_invoice_id'], 'inv2');
              data = [
                {
                  'product_name': 'Received',
                  'in_invoice_id': 'inv2',
                  'quantity': 4,
                  'first_quantity': 10,
                  'unit_cost': 2000,
                  'batch_number': 'LOT-33',
                },
                {
                  'product_name': 'Foreign',
                  'in_invoice_id': 'inv1',
                  'quantity': 30,
                },
              ];
            }
          }
          if (path.endsWith('/internal-transfer/list'))
            data = [
              for (final name in ['Flow', 'Ceramic'])
                {
                  'invoice_number': 'TRA-1',
                  'direction_label': 'Oyudent → Centech',
                  'product_name': name,
                  'quantity': 1,
                  'gross_line_after': 550,
                },
            ];
          if (path.endsWith('/in-invoice/list')) {
            expect(params['branch_id'], anyOf('A', 'B'));
            data = [
              {'id': 'inv2', 'invoice_number': 'INV-2', 'branch_id': 'B'},
              {'id': 'inv2', 'invoice_number': 'INV-X', 'branch_id': 'A'},
              {'id': 'rec3', 'invoice_number': 'INV-3', 'branch_id': 'A'},
            ];
          }
          if (path.endsWith('/order/list'))
            data = [
              {'id': 'out1', 'invoice_number': 'OUT-1', 'branch_id': 'B'},
            ];
          if (path.endsWith('/order/detail/out1'))
            data = {
              'branch_id': 'B',
              'items': [
                {'quantity': 3, 'product_name': 'Sold'},
              ],
            };
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
          );
        }),
      );
    });
  }
}
