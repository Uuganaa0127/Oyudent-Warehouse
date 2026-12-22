import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  testWidgets(
    'editing a sold multi-lot receipt retains original quantities and stock IDs',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 1000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map? saved;
      final details = [
        {
          'id': 'wrong',
          'branch_id': 'other',
          'first_quantity': '100',
          'product_id': 'p',
          'variant_id': 'v',
          'warehouse_id': 'w',
        },
        for (final lot in ['A', 'B'])
          {
            'id': 'stock-$lot',
            'product_id': 'p',
            'variant_id': 'v',
            'warehouse_id': 'w',
            'branch_id': 'b',
            'first_quantity': lot == 'A' ? '100' : '50',
            'quantity': lot == 'A' ? '70' : '50',
            'batch_number': lot,
            'include_in_stock_report': true,
            'unit_cost': '10',
            'net_unit_price': '10',
            'gross_unit_price': '11',
            'expiration_date': '2028-01-01T00:00:00Z',
          },
      ];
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
          await tester.tap(find.byTooltip('Орлогын баримт засах'));
          await tester.pumpAndSettle();
          expect(find.text('CT-1, CT-2'), findsOneWidget);
          expect(find.textContaining('OY-1'), findsNothing);
          final number = find.widgetWithText(TextField, 'Нэхэмжлэхийн дугаар');
          expect(tester.widget<TextField>(number).controller!.text, 'R-1');
          final quantities = find.widgetWithText(TextField, 'Тоо хэмжээ');
          expect(quantities, findsNWidgets(2));
          expect(
            tester.widget<TextField>(quantities.at(0)).controller!.text,
            '100',
          );
          expect(
            tester.widget<TextField>(quantities.at(1)).controller!.text,
            '50',
          );
          final lots = find.widgetWithText(TextField, 'Лот / цувралын дугаар');
          expect(tester.widget<TextField>(lots.at(0)).controller!.text, 'A');
          expect(tester.widget<TextField>(lots.at(1)).controller!.text, 'B');
          final save = find.text('Орлогын баримт хадгалах');
          await tester.ensureVisible(save);
          await tester.tap(save);
          await tester.pumpAndSettle();
          expect(saved, isNotNull);
          final rows = (saved!['list'] as List).single['lines'] as List;
          expect(saved!['invoice_number'], 'R-1');
          expect(saved!['branchId'], 'b');
          expect(rows.every((r) => !r.containsKey('placements')), isTrue);
          expect(rows.map((r) => r['quantity']), [100, 50]);
          expect(rows.map((r) => r['stock_id']), ['stock-A', 'stock-B']);
          expect(rows.map((r) => r['batch_number']), ['A', 'B']);
          expect(
            rows.every((r) => r['include_in_stock_report'] == true),
            isTrue,
          );
          expect(tester.takeException(), isNull);
        },
        () => MockClient((req) async {
          final path = req.url.path;
          dynamic data = [];
          if (path.endsWith('/in-invoice/list'))
            data = [
              {
                'id': 'receipt',
                'branch_id': 'b',
                'invoice_number': '',
                'invoiceNo': 'R-1',
                'invoice_date': '2026-12-17',
              },
            ];
          if (path.endsWith('/branch/list'))
            data = [
              {'id': 'b', 'name': 'Branch'},
            ];
          if (path.endsWith('/warehouse/locations'))
            data = {
              'warehouses': [
                {'id': 'w', 'name': 'Shelf'},
              ],
              'locations': [
                for (final id in ['CT-1', 'CT-2', 'OY-1'])
                  {'id': id, 'code': id, 'warehouse_id': 'w'},
              ],
              'rows': [
                for (final id in ['CT-1', 'CT-2', 'OY-1'])
                  {
                    'branch_id': id == 'OY-1' ? 'other' : 'b',
                    'stock_id': 'stock-A',
                    'warehouse_id': 'w',
                    'location_id': id,
                    'code': id,
                  },
              ],
            };
          if (path.endsWith('/product/list'))
            data = [
              {'id': 'p', 'name': 'Resin'},
            ];
          if (path.endsWith('/product/variant/list'))
            data = [
              {'id': 'v', 'product_id': 'p', 'barcode': '123'},
            ];
          if (path.endsWith('/stock-detail/list')) {
            expect(req.url.queryParameters['branch_id'], 'b');
            data = details;
          }
          if (path.endsWith('/get-available-stocks'))
            data = [
              for (final r in details) {...r, 'in_invoice_id': 'receipt'},
            ];
          if (req.method == 'POST' && path.endsWith('/in-invoice/')) {
            saved = jsonDecode(req.body);
            data = 'receipt';
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode({'status': 'success', 'data': data})),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
    },
  );
}
