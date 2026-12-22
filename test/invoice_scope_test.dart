import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  testWidgets(
    'Centech invoices use printed numbers and exclude mixed-branch headers and lines',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const unknown = 'Нэхэмжлэхийн дугаар байхгүй';
      Future<void> tap(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: IncomingInvoicesPage(
                  apiToken: 'fixture',
                  branches: const [
                    {'id': 'A', 'name': 'Oyudent'},
                    {'id': 'B', 'name': 'Centech'},
                  ],
                  initialBranchId: 'B',
                  onReload: () async {},
                  onStock: (_, _) => true,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('C-001'), findsOneWidget);
          expect(find.text('C-002'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(find.textContaining('Unscoped'), findsNothing);
          await tap('C-001');
          expect(find.text('Received'), findsOneWidget);
          expect(find.text('Linked without branch'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(find.textContaining('Unscoped'), findsNothing);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.tap(find.byType(DropdownButton<bool>));
          await tester.pumpAndSettle();
          await tap('Зарлагын баримт');
          expect(find.text('Opaque-database-key'), findsNothing);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(find.textContaining('Unscoped'), findsNothing);
          await tap(unknown);
          expect(find.text('C-OUT-003'), findsOneWidget);
          expect(find.text('Sold'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tap('C-OUT-004');
          expect(find.textContaining('Foreign'), findsNothing);
          expect(
            find.text('Барааны жагсаалтыг татаж чадсангүй.'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
        () => MockClient((request) async {
          final path = request.url.path;
          final params = request.url.queryParameters;
          expect(request.method, 'GET');
          expect(params['branch_id'], 'B', reason: path);
          Object data;
          if (path.endsWith('/in-invoice/list')) {
            data = [
              {
                'id': 'in1',
                'invoice_number': '  ',
                'invoiceNumber': '  C-001 ',
                'branch_id': 'B',
              },
              {
                'id': 'in2',
                'in_invoice': {'number': 'C-002'},
                'branch_id': 'B',
              },
              {'id': 'bad', 'invoice_number': 'Foreign', 'branch_id': 'A'},
              {
                'id': 'conflict',
                'invoice_number': 'Foreign identified by branch name',
                'branch_name': 'Oyudent',
                'branch_id': 'B',
              },
              {
                'id': 'bad2',
                'invoice_number': 'Foreign camel',
                'branchId': 'A',
              },
              {'id': 'unknown', 'invoice_number': 'Unscoped'},
            ];
          } else if (path.endsWith('/stock-detail/list')) {
            expect(params['in_invoice_id'], 'in1');
            data = [
              {
                'product_name': 'Received',
                'branch_id': 'B',
                'in_invoice_id': 'in1',
                'quantity': 1,
              },
              {
                'product_name': 'Linked without branch',
                'in_invoice_id': 'in1',
                'quantity': 2,
              },
              {
                'product_name': 'Foreign branch',
                'branch_id': 'A',
                'in_invoice_id': 'in1',
              },
              {
                'product_name': 'Foreign branch name',
                'branch_id': 'B',
                'branch_name': 'Oyudent',
                'in_invoice_id': 'in1',
              },
              {
                'product_name': 'Foreign receipt',
                'branch_id': 'B',
                'inInvoiceId': 'other',
              },
              {
                'product_name': 'Foreign nested',
                'in_invoice': {'branch_id': 'A', 'id': 'in1'},
              },
              {'product_name': 'Unscoped'},
            ];
          } else if (path.endsWith('/order/list')) {
            data = [
              {
                'id': 'Opaque-database-key',
                'invoice_number': ' ',
                'branch_id': 'B',
              },
              {'id': 'out4', 'invoice_no': 'C-OUT-004', 'branch_id': 'B'},
              {'id': 'bad', 'invoice_number': 'Foreign', 'branch_id': 'A'},
              {'id': 'unknown', 'invoice_number': 'Unscoped'},
            ];
          } else if (path.endsWith('/order/detail/Opaque-database-key')) {
            data = {
              'id': 'Opaque-database-key',
              'branch_id': 'B',
              'invoiceNumber': 'C-OUT-003',
              'items': [
                {'product_name': 'Sold', 'quantity': 3},
                {'product_name': 'Foreign branch', 'branchId': 'A'},
                {'product_name': 'Foreign order', 'order_id': 'other'},
              ],
            };
          } else if (path.endsWith('/order/detail/out4')) {
            data = {
              'id': 'out4',
              'branch_id': 'A',
              'items': [
                {'product_name': 'Foreign item'},
              ],
            };
          } else {
            fail('Unexpected request $path');
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
          );
        }),
      );
    },
  );
}
