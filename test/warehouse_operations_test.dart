import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  testWidgets(
    'Live expiry and lot trace read branch stock and exact delivered lots',
    (tester) async {
      final expiry = DateTime.now()
          .add(const Duration(days: 10))
          .toIso8601String();
      final requests = <String>[];
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text).last);
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'fixture', userName: 'Worker'),
            ),
          );
          await tester.pumpAndSettle();
          await tap('Хяналт');
          await tap('Хугацааны хяналт');
          expect(find.textContaining('LOT-42'), findsOneWidget);
          expect(find.textContaining('L-A201'), findsNothing);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tap('Цувралын мөрдөлт');
          await tester.enterText(find.byType(TextField), 'lot-42');
          await tap('Лотоор хайх');
          expect(
            requests.where((s) => s.endsWith('/order/detail/9')),
            hasLength(1),
          );
          expect(find.textContaining('Clinic 1'), findsOneWidget);
          expect(find.textContaining('CEN-OUT-9'), findsOneWidget);
          expect(find.textContaining('CEN-IN-1'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(
            requests.where((s) => s.contains('/order/detail/')),
            hasLength(1),
          );
          expect(find.textContaining('Other clinic'), findsNothing);
          expect(find.textContaining('Хайлт дутуу'), findsNothing);
        },
        () => MockClient((req) async {
          expect(req.method, 'GET');
          requests.add(req.url.path);
          if (req.url.path.contains('/order/')) {
            expect(req.url.queryParameters['branch_id'], '1');
          }
          Object data = [];
          if (req.url.path.endsWith('/branch/ref'))
            data = [
              {'id': 1, 'name': 'Centech'},
              {'id': 2, 'name': 'Oyudent'},
            ];
          if (req.url.path.endsWith('/get-available-stocks'))
            data = [
              {
                'product_id': 2,
                'product_name': 'Real resin',
                'branch_id': 1,
                'in_invoice_number': 'CEN-IN-1',
                'lot_no': 'LOT-42',
                'quantity': 5,
                'expiration_date': expiry,
              },
              {
                'product_id': 2,
                'product_name': 'Foreign resin',
                'branchId': 2,
                'lot_no': 'LOT-42',
                'quantity': 88,
                'expiration_date': expiry,
              },
            ];
          if (req.url.path.endsWith('/order/list'))
            data = [
              {
                'id': 9,
                'status_code': 'ORDER_STATUS_DELIVERED',
                'branch_id': 1,
              },
              {
                'id': 10,
                'status_code': 'ORDER_STATUS_DELIVERED',
                'branch_id': 2,
              },
              {'id': 11, 'status_code': 'ORDER_STATUS_DELIVERED'},
            ];
          if (req.url.path.endsWith('/order/detail/9'))
            data = {
              'branch_id': 1,
              'company_name': 'Clinic 1',
              'invoiceNumber': 'CEN-OUT-9',
              'items': [
                {'lot_no': 'LOT-42', 'quantity': 1},
                {
                  'lot_no': 'LOT-42',
                  'quantity': 9,
                  'branch_id': 2,
                  'product_name': 'Foreign order item',
                },
              ],
            };
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
          );
        }),
      );
    },
  );
}
