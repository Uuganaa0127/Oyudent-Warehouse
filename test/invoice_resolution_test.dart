import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

const _branches = [
  {'id': 'B', 'name': 'Centech'},
  {'id': 'A', 'name': 'Oyudent'},
];

http.Response _reply(Object data) => http.Response.bytes(
  utf8.encode(jsonEncode({'status': 'success', 'data': data})),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets(
    'Stock IDs resolve receipt numbers and open the selected branch invoice',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1360, 960);
      addTearDown(t.view.reset);
      var lookups = 0;
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'fixture', userName: 'tester'),
            ),
          );
          await t.pumpAndSettle();
          expect(find.textContaining('CT-001'), findsOneWidget);
          expect(find.textContaining('CT-002'), findsOneWidget);
          expect(find.textContaining('CT-003'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(find.textContaining('Ambiguous'), findsNothing);
          expect(find.textContaining('Not a receipt'), findsNothing);
          expect(lookups, 1);
          await t.tap(find.text('Stock-only link'));
          await t.pumpAndSettle();
          await t.tap(find.text('Нэхэмжлэх харах'));
          await t.pumpAndSettle();
          expect(find.text('CT-001'), findsOneWidget);
          expect(find.text('Line on matching invoice'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          await t.pageBack();
          await t.pumpAndSettle();
          await t.tap(find.text('Бараа').last);
          await t.pumpAndSettle();
          expect(find.textContaining('CT-001 · CT-002'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(lookups, 1);
          expect(t.takeException(), isNull);
        },
        () => MockClient((r) async {
          final path = r.url.path, query = r.url.queryParameters;
          expect(r.method, 'GET');
          if (path.endsWith('/branch/ref')) return _reply(_branches);
          if (path.endsWith('/get-available-stocks')) {
            return _reply([
              for (final (index, name) in [
                'Stock-only link',
                'Header link',
                'Detail link',
                'Other stock',
                'Collision',
              ].indexed)
                {
                  'product_id': index == 1 ? 1 : index + 1,
                  if (index == 0) 'id': 's0' else 'stock_id': 's$index',
                  'product_name': name,
                  'branch_id': 'B',
                  if (index == 0) 'qty': 3 else 'quantity': 3,
                  if (index != 0) 'unit_cost': 12,
                  'number': 'Not a receipt',
                  'warehouse_id': 1,
                  if (index == 0)
                    'in_invoice_id': '00000000-0000-0000-0000-000000000000',
                  if (index == 1) ...{'in_invoice_id': '', 'invoiceId': 'r2'},
                  if (index == 2) 'inInvoice': {'id': 'r3'},
                },
            ]);
          }
          if (path.endsWith('/in-invoice/list')) {
            expect(query['branch_id'], 'B');
            return _reply([
              {
                'branch_id': 'A',
                'id': 'r1',
                'invoice_number': 'Foreign header',
              },
              {'branch_id': 'B', 'id': 'r1', 'number': 'CT-001'},
              {
                'branch_id': 'B',
                'id': ' ',
                'in_invoice_id': 'r2',
                'inInvoiceNo': 'CT-002',
              },
              {'branch_id': 'B', 'id': 'r3', 'invoice_number': '-'},
              {
                'branch_id': 'B',
                'id': 'wrong',
                'invoice_number': 'Foreign mismatch',
              },
            ]);
          }
          if (path.endsWith('/stock-detail/list')) {
            expect(query['branch_id'], 'B');
            if (query['in_invoice_id'] != null) {
              expect(query['in_invoice_id'], 'r1');
              return _reply([
                {
                  'stock_id': 's0',
                  'in_invoice_id': 'r1',
                  'product_name': 'Line on matching invoice',
                  'quantity': 1,
                },
                {
                  'branch_id': 'A',
                  'in_invoice_id': 'r1',
                  'product_name': 'Foreign line',
                },
                {
                  'branch_id': 'B',
                  'invoiceID': 'another',
                  'product_name': 'Foreign invoice',
                },
                {'branch_id': 'B', 'product_name': 'Foreign unlinked'},
              ]);
            }
            lookups++;
            return _reply([
              {
                'stockId': 's0',
                'product_id': 1,
                'in_invoice_id': 'r1',
                'branch_id': 'B',
                'unit_cost': 12,
              },
              {
                'stock_id': 's0',
                'product_id': 1,
                'in_invoice_id': 'other',
                'branch_id': 'A',
                'invoice_number': 'Foreign detail',
              },
              {'id': 's2', 'in_invoice_id': 'r3', 'in_invoice_num': 'CT-003'},
              {
                'id': 's3',
                'warehouseId': 2,
                'in_invoice_id': 'wrong',
                'branch_id': 'B',
              },
              {
                'id': 's3',
                'productId': 1,
                'in_invoice_id': 'wrong',
                'branch_id': 'B',
              },
              for (final key in ['x', 'y'])
                {
                  'id': 's4',
                  'product_id': 5,
                  'in_invoice_id': key,
                  'branch_id': 'B',
                  'invoice_number': 'Ambiguous $key',
                },
            ]);
          }
          return _reply([]);
        }),
      );
    },
  );

  testWidgets(
    'Missing receipt header numbers recover from verified detail rows in one branch request',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1240, 900);
      addTearDown(t.view.reset);
      var calls = 0;
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: IncomingInvoicesPage(
                  apiToken: 'fixture',
                  initialBranchId: 'B',
                  branches: _branches,
                  onReload: () async {},
                  onStock: (_, _) => true,
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('CT-900'), findsOneWidget);
          expect(find.text('CT-901'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(find.textContaining('database-id'), findsNothing);
          expect(calls, 1);
          expect(t.takeException(), isNull);
        },
        () => MockClient((r) async {
          expect(r.method, 'GET');
          expect(r.url.queryParameters['branch_id'], 'B');
          if (r.url.path.endsWith('/in-invoice/list')) {
            return _reply([
              for (final i in [900, 901, 902])
                {
                  'id': 'database-id-$i',
                  'branch_id': 'B',
                  'invoice_number': '  ',
                },
              {'id': 'foreign', 'branch_id': 'A', 'invoice_number': 'Foreign'},
            ]);
          }
          if (r.url.path.endsWith('/stock-detail/list')) {
            calls++;
            return _reply([
              {
                'branch_id': 'A',
                'in_invoice_id': 'database-id-900',
                'invoice_number': 'Foreign detail',
              },
              for (final i in [900, 901])
                {
                  'in_invoice': {'id': 'database-id-$i', 'number': 'CT-$i'},
                },
              {
                'branch_id': 'B',
                'in_invoice_id': 'database-id-902',
                'invoiceId': 'different',
                'invoice_number': 'Foreign conflicting link',
              },
            ]);
          }
          return _reply([]);
        }),
      );
    },
  );
}
