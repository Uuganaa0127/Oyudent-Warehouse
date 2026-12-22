import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/oyudent_api.dart';

const branches = [
  {'id': 'a', 'name': 'Oyudent'},
  {'id': 'b', 'name': 'Centech'},
];
const locations = {
  'warehouses': [
    {'id': 1, 'name': 'Foreign warehouse', 'branch_id': 'a'},
    {'id': 2, 'name': 'Local warehouse', 'branch_id': 'b'},
  ],
  'locations': [
    {'id': 3, 'warehouse_id': 1, 'code': 'OY-1'},
    {'id': 4, 'warehouse_id': 2, 'code': 'CT-2'},
    {'id': 5, 'warehouse_id': 2, 'code': 'OY-3', 'branch_name': 'Oyudent'},
  ],
  'rows': [
    {'warehouse_id': 1, 'location_id': 3, 'product': 'Foreign warehouse stock'},
    {'warehouse_id': 2, 'location_id': 3, 'product': 'Foreign shelf stock'},
    {
      'warehouse_id': 2,
      'location_id': 4,
      'product': 'Foreign branch stock',
      'branch': 'Oyudent',
    },
    {'warehouse_id': 2, 'location_id': 5, 'product': 'Foreign branch shelf'},
    {
      'warehouse_id': 2,
      'location_id': 4,
      'product': 'Resin',
      'qty': '12',
      'code': 'CT-2',
      'in_invoice_id': 'invoice-id',
      'branch': 'Centech',
    },
  ],
  'history': [
    {'warehouse_id': 1, 'product': 'Foreign history'},
    {'warehouse_id': 2, 'product': 'Foreign history', 'branch_name': 'Oyudent'},
    {'warehouse_id': 2, 'product': 'Local history', 'branch_id': 'b'},
  ],
};

http.Response response(Object data) => http.Response.bytes(
  utf8.encode(jsonEncode({'status': 'success', 'data': data})),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets(
    'shelf view filters mixed references, rows, history and invoice numbers',
    (t) async {
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              home: ShelfPage(
                api: OyudentApi('test'),
                branch: 'b',
                branches: branches,
                embedded: true,
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('Local warehouse'), findsOneWidget);
          expect(find.text('Resin'), findsOneWidget);
          expect(find.textContaining('№ CT-11'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(find.text('Түүх · 1'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
        () => MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.queryParameters['branch_id'], 'b');
          if (request.url.path.endsWith('/warehouse/locations'))
            return response(locations);
          expect(request.url.path, endsWith('/in-invoice/list'));
          return response([
            {
              'id': 'invoice-id',
              'branch_id': 'a',
              'invoice_number': 'Foreign invoice',
            },
            {'id': 'invoice-id', 'branch_id': 'b', 'invoice_number': 'CT-11'},
          ]);
        }),
      );
    },
  );

  testWidgets(
    'a failed shelf lookup can be retried without global warehouse data',
    (t) async {
      var requests = 0;
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: IncomingInvoicesPage(
                  apiToken: 'fixture',
                  initialBranchId: 'b',
                  branches: branches,
                  onReload: () async {},
                  onStock: (_, _) => true,
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          await t.tap(find.text('Орлого нэмэх'));
          await t.pumpAndSettle();
          expect(find.text('Дахин оролдох'), findsOneWidget);
          expect(find.text('Орлогын баримт хадгалах'), findsNothing);
          await t.tap(find.text('Дахин оролдох'));
          await t.pumpAndSettle();
          expect(requests, 2);
          expect(find.text('Тавиурын дугаар'), findsOneWidget);
          expect(find.text('Орлогын баримт хадгалах'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
        () => MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.queryParameters['branch_id'], 'b');
          expect(request.url.path, isNot(endsWith('/warehouse/ref/list')));
          if (request.url.path.endsWith('/warehouse/locations')) {
            if (++requests == 1) return http.Response('Unavailable', 503);
            return response(locations);
          }
          return response([]);
        }),
      );
    },
  );
}
