import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

Future<void> tap(WidgetTester t, String label) async {
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Uses signed-in branch ids, lists warehouses and filters transfers',
    (t) async {
      var fail = false;
      final ids = <String>[];
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'test', userName: 'Test'),
            ),
          );
          await t.pumpAndSettle();
          await t.tap(find.byKey(const ValueKey('compare-branches')));
          await t.pumpAndSettle();
          expect(ids, ['A', 'A', 'B']);
          expect(find.text('9'), findsOneWidget);
          expect(find.text('4'), findsOneWidget);
          expect(find.text('110'), findsNothing);
          await tap(t, 'Агуулах');
          expect(find.text('Main shelf'), findsOneWidget);
          expect(find.text('Empty shelf'), findsOneWidget);
          expect(find.text('Elsewhere'), findsNothing);
          await tap(t, 'Шилжүүлэг');
          expect(find.textContaining('IN-1'), findsOneWidget);
          expect(find.textContaining('IN-2'), findsOneWidget);
          expect(find.textContaining('IN-3'), findsNothing);
          await tap(t, 'Үлдэгдэл');
          fail = true;
          await t.tap(find.byTooltip('Шинэчлэх'));
          await t.pumpAndSettle();
          expect(
            find.textContaining('Centech · Үлдэгдэл татаж чадсангүй'),
            findsOneWidget,
          );
          expect(find.text('—'), findsOneWidget);
          expect(find.text('9'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
        () => MockClient((r) async {
          expect(r.headers['Authorization'], 'Bearer test');
          expect(r.method, 'GET');
          final path = r.url.path;
          var data = <Map<String, dynamic>>[];
          if (path.endsWith('/branch/ref'))
            data = [
              {'id': 'A', 'name': 'Оюудент ХХК'},
              {'branch_id': 'B', 'branch_name': 'Сэнтех'},
              {'id': 'X', 'name': 'Other'},
            ];
          if (path.endsWith('/get-available-stocks')) {
            final id = r.url.queryParameters['branch_id']!;
            ids.add(id);
            if (fail && id == 'B') return http.Response('{}', 403);
            data = [
              {
                'branch_id': id,
                'product_id': 42,
                'variant_id': 7,
                'warehouse_id': id,
                'product_name': 'Flow',
                'quantity': id == 'A' ? 6 : 4,
              },
              if (id == 'A')
                {
                  'branch_id': id,
                  'product_id': '42',
                  'variant_id': '7',
                  'warehouse_id': id,
                  'product_name': 'Flow',
                  'quantity': 3,
                },
              {
                'branch_id': 'X',
                'product_id': 42,
                'variant_id': 7,
                'product_name': 'Flow',
                'quantity': 101,
              },
            ];
          }
          if (path.endsWith('/warehouse/ref/list'))
            data = [
              {'id': 'A', 'name': 'Main shelf', 'branch_id': 'A'},
              {'id': 'C', 'branch_id': 'B', 'name': 'Empty shelf'},
              {'id': 'D', 'branch_id': 'X', 'name': 'Elsewhere'},
              {'id': 'A', 'branchId': 'X', 'name': 'Elsewhere'},
            ];
          if (path.endsWith('/order/internal-transfer/list'))
            data = [
              {
                'order_id': 'transfer-1',
                'from_branch_id': 'A',
                'to_branch_id': 'B',
              },
              {
                'order_id': 'transfer-1',
                'invoice_number': 'IN-1',
                'from_branch_id': 'A',
                'to_branch_id': 'B',
              },
              {
                'invoice_number': '',
                'order': {'invoiceNumber': 'IN-2'},
                'direction_label': 'Сэнтех → Оюудент',
              },
              {
                'invoice_number': 'IN-3',
                'from_branch_id': 'X',
                'to_branch_id': 'A',
              },
            ];
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
            headers: {'Content-Type': 'application/json; charset=utf-8'},
          );
        }),
      );
    },
  );
}
