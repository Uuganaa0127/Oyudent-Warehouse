import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [375.0, 1240.0]) {
    testWidgets('Partial transfer report plus receipts and orders at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 820);
      addTearDown(t.view.reset);
      await t.pumpWidget(const OyudentWarehouseApp());
      await t.pumpAndSettle();
      final theme = t.widget<MaterialApp>(find.byType(MaterialApp)).theme;
      final read = <String>{};
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Future<void> search(String query) async {
        await t.enterText(find.byType(TextField), query);
        await t.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              home: const WarehouseHome(token: 'fixture', userName: 'Staff'),
            ),
          );
          await t.pumpAndSettle();
          await tap(find.byKey(const ValueKey('compare-branches')));
          await tap(find.text('Бараа'));
          expect(
            read,
            containsAll([
              'orders A',
              'orders B',
              'receipts A',
              'receipts B',
              'o1',
              'receipt 3',
            ]),
          );
          // The same shipment can appear in the report, in the order list,
          // and as an incoming receipt. The first row is counted once.
          expect(
            find.textContaining('5 нэхэмжлэх · 6 мөр · 21 ш'),
            findsOneWidget,
          );
          await search('V-23');
          expect(find.text('Recovered line'), findsOneWidget);
          await tap(find.text('Recovered line'));
          expect(find.text('Resin'), findsOneWidget);
          expect(find.text('Recovered line'), findsOneWidget);
          expect(find.text('Foreign'), findsNothing);
          await t.pageBack();
          await t.pumpAndSettle();
          await search('IN-3');
          expect(find.text('Original receipt quantity'), findsOneWidget);
          expect(
            find.textContaining('1 нэхэмжлэх · 1 мөр · 4 ш'),
            findsOneWidget,
          );
          await search('OUT-5');
          expect(find.text('Nested buyer'), findsOneWidget);
          await search('legal');
          expect(find.text('Legal name'), findsOneWidget);
          await search('Foreign');
          expect(find.textContaining('0 нэхэмжлэх'), findsOneWidget);
          await search('');
          await tap(find.byTooltip('Шилжүүлгийн чиглэл'));
          await tap(find.text('Oyudent → Centech').last);
          expect(
            find.textContaining('4 нэхэмжлэх · 5 мөр · 18 ш'),
            findsOneWidget,
          );
          await tap(find.text('Нэхэмжлэх'));
          expect(find.text('OUT-1'), findsOneWidget);
          expect(find.textContaining('Орлого № IN-1'), findsOneWidget);
          expect(find.text('OUT-2'), findsNothing);
          expect(t.takeException(), isNull);
        },
        () => MockClient((request) async {
          final path = request.url.path;
          final branch = request.url.queryParameters['branch_id'];
          expect(request.method, 'GET');
          Object data = [];
          if (path.endsWith('/branch/ref'))
            data = [
              {'id': 'A', 'name': 'Оюудент'},
              {'id': 'B', 'name': 'Сэнтех'},
              {'id': 'X', 'name': 'External'},
            ];
          if (path.endsWith('/branch/list'))
            data = [
              {
                'id': 'A',
                'company': {'name': 'Oyudent LLC', 'id': 'AA'},
              },
              {
                'id': 'B',
                'company': {'name': 'Centech LLC', 'id': 'BB'},
              },
              {'id': 'Z', 'name': 'Сэнтех', 'company_id': 'Other'},
            ];
          if (path.endsWith('/internal-transfer/list')) {
            data = [
              for (var i = 0; i < 2; i++)
                {
                  'invoice_number': 'OUT-1',
                  'direction_label': 'Оюудент → Сэнтех',
                  'invoice_date': '2026-12-10',
                  'product_name': 'Resin',
                  'quantity': 1,
                  'order_item_id': 'l1',
                },
              {
                'invoice_number': 'OUT-2',
                'direction_label': 'Сэнтехээс Оюудент руу',
                'product_name': 'Return transfer',
                'quantity': 3,
              },
              {
                'order_id': 'cancel',
                'direction_label': 'Oyudent → Centech',
                'product_name': 'Foreign',
                'quantity': 91,
              },
            ];
          }
          if (path.endsWith('/order/list')) {
            read.add('orders $branch');
            data = [
              {
                'id': 'o1',
                'branch_id': 'A',
                'invoice_number': 'OUT-1',
                'invoice_date': '2026-12-10',
                'status_code': 'ORDER_STATUS_DELIVERED',
              },
              {
                'id': 'o3',
                'branch_id': 'A',
                'invoice_number': 'OUT-3',
                'receiving_invoice_id': 'r3',
                'status_code': 'ORDER_STATUS_SHIPPING',
              },
              {
                'id': 'o4',
                'branch_id': 'A',
                'invoice_number': 'OUT-4',
                'company_name': 'СЭНТЕХ ХХК',
                'status_code': 'ORDER_STATUS_DELIVERED',
                'items': [
                  {'product_name': 'Legal name', 'quantity': 5},
                ],
              },
              {
                'id': 'o5',
                'branch_id': 'A',
                'invoice_number': 'OUT-5',
                'company': {'id': 'BB'},
                'status_code': 'ORDER_STATUS_DELIVERED',
                'items': [
                  {'product_name': 'Nested buyer', 'quantity': 6},
                ],
              },
              for (final e in [
                ('wrong', 'Centech Clinic', 'DELIVERED'),
                ('cancel', 'Сэнтех', 'CANCELLED'),
                ('draft', 'Сэнтех', 'DRAFT'),
              ])
                {
                  'id': e.$1,
                  'branch_id': 'A',
                  'company_name': e.$2,
                  'invoice_number': 'Foreign',
                  'status_code': 'ORDER_STATUS_${e.$3}',
                  'items': [
                    {'product_name': 'Foreign', 'quantity': 51},
                  ],
                },
              {
                'id': 'foreign',
                'branch_id': 'X',
                'receiving_branch_id': 'B',
                'invoice_number': 'Foreign',
                'status_code': 'ORDER_STATUS_DELIVERED',
              },
            ];
          }
          if (path.endsWith('/in-invoice/list')) {
            read.add('receipts $branch');
            data = [
              {
                'id': 'r1',
                'branch_id': 'B',
                'invoice_number': 'IN-1',
                'order': {'id': 'o1', 'branch_id': 'A'},
              },
              {
                'id': 'r3',
                'branch_id': 'B',
                'source_branch_id': 'A',
                'invoice_number': 'IN-3',
              },
              {
                'id': 'conflict',
                'branch_id': 'B',
                'source_branch_id': 'A',
                'source_order_id': 'foreign1',
                'order': {'id': 'foreign2', 'branch_id': 'X'},
                'invoice_number': 'Foreign',
              },
              {
                'id': 'r4',
                'branch_id': 'X',
                'source_order_id': 'o4',
                'invoice_number': 'Foreign',
              },
            ];
          }
          if (path.endsWith('/order/detail/o1')) {
            read.add('o1');
            expect(branch, 'A');
            data = {
              'id': 'o1',
              'branch_id': 'A',
              'invoice_number': 'OUT-1',
              'items': [
                {'product_name': 'Resin', 'quantity': 1, 'order_item_id': 'l1'},
                {
                  'product_name': 'Recovered line',
                  'order_item_id': 'l2',
                  'ref_number': 'V-23',
                  'quantity': 2,
                },
                {'product_name': 'Foreign', 'branch_id': 'X', 'quantity': 70},
                {
                  'product_name': 'Foreign',
                  'destinationBranchId': 'X',
                  'quantity': 70,
                },
                {
                  'product_name': 'Foreign',
                  'source_branch_id': 'X',
                  'quantity': 70,
                },
              ],
            };
          }
          if (path.endsWith('/stock-detail/list') &&
              request.url.queryParameters['in_invoice_id'] == 'r3') {
            read.add('receipt 3');
            expect(branch, 'B');
            data = [
              {
                'in_invoice_id': 'r3',
                'branch_id': 'B',
                'source_branch_id': 'X',
                'product_name': 'Foreign',
                'received_quantity': 88,
              },
              {
                'in_invoice_id': 'r3',
                'branch_id': 'B',
                'product_name': 'Original receipt quantity',
                'quantity': 1,
                'received_quantity': 4,
              },
            ];
          }
          if (path.endsWith('/box-requests'))
            data = {'admin': false, 'requests': []};
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
          );
        }),
      );
    });
  }
}
