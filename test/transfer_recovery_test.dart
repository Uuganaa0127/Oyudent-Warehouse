import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  testWidgets(
    'Recover capped orders and both receipts without crossing branches',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 900);
      addTearDown(t.view.reset);
      final reads = <String>[];
      var orderMissing = false;
      const forward = {
        'id': 'sale',
        'branch_id': 'A',
        'invoice_number': 'OUT-11',
        'company_id': 'buyer-ct',
        'status_code': 'ORDER_STATUS_DELIVERED',
        'items': [
          {'product_name': 'Resin', 'quantity': 2},
        ],
      };
      const reverse = {
        'id': 'return',
        'branch_id': 'B',
        'invoice_number': 'OUT-22',
        'status_code': 'ORDER_STATUS_DELIVERED',
      };
      const receipts = {'r3': 'Cement', 'r4': 'Porcelain'};
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'fixture', userName: 'Staff'),
            ),
          );
          await t.pumpAndSettle();
          await tap(find.byKey(const ValueKey('compare-branches')));
          await tap(find.text('Нэхэмжлэх'));
          expect(
            reads,
            containsAll(['buyers', 'repeated', 'shared', 'r3', 'r4']),
          );
          expect(reads.where((read) => read == 'shared'), hasLength(1));
          expect(find.textContaining('дутуу'), findsWidgets);
          expect(
            find.textContaining('2 нэхэмжлэх · 3 мөр · 9 ш'),
            findsOneWidget,
          );
          await tap(find.byTooltip('Эх сурвалж харах'));
          expect(
            find.textContaining('Oyudent · Зарлага · 1 · дутуу'),
            findsOneWidget,
          );
          expect(find.text('Centech · Зарлага · 1'), findsOneWidget);
          await tap(find.text('Хаах'));
          expect(find.text('OUT-11'), findsOneWidget);
          expect(find.text('OUT-22'), findsOneWidget);
          for (final id in receipts.keys) {
            expect(find.textContaining('Орлого № IN-$id'), findsOneWidget);
          }
          expect(find.textContaining('Foreign'), findsNothing);
          await tap(find.text('Бараа'));
          for (final product in ['Resin', ...receipts.values]) {
            expect(find.text(product), findsOneWidget);
          }
          expect(find.textContaining('Foreign'), findsNothing);
          await tap(find.byTooltip('Шилжүүлгийн чиглэл'));
          await tap(find.text('Oyudent → Centech').last);
          expect(
            find.textContaining('1 нэхэмжлэх · 1 мөр · 2 ш'),
            findsOneWidget,
          );
          expect(find.text('Resin'), findsOneWidget);
          await tap(find.byTooltip('Шилжүүлгийн чиглэл'));
          await tap(find.text('Centech → Oyudent').last);
          expect(
            find.textContaining('1 нэхэмжлэх · 2 мөр · 7 ш'),
            findsOneWidget,
          );
          expect(find.text('Resin'), findsNothing);

          // Only the receiving invoices identify the order this time.
          // Check the original sender against the POS detail and ensure a
          // split delivery contributes its original seven units just once.
          orderMissing = true;
          await tap(find.byTooltip('Шинэчлэх'));
          expect(reads.where((read) => read == 'recover sender'), hasLength(1));
          expect(
            find.textContaining('1 нэхэмжлэх · 1 мөр · 7 ш'),
            findsOneWidget,
          );
          expect(find.text('Cement'), findsOneWidget);
          await tap(find.text('Нэхэмжлэх'));
          expect(find.text('OUT-22'), findsOneWidget);
          expect(find.textContaining('Foreign'), findsNothing);
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          expect(req.method, 'GET');
          final path = req.url.path;
          final query = req.url.queryParameters;
          final branch = query['branch_id'];
          Object data = [];
          var capped = false;
          if (path.endsWith('/branch/ref')) {
            data = [
              {'id': 'A', 'name': 'Oyudent'},
              {'id': 'B', 'name': 'Centech'},
            ];
          }
          if (path.endsWith('/company/ref')) {
            reads.add('buyers');
            data = [
              {'id': 'buyer-ct', 'name': 'Centech LLC'},
            ];
          }
          if (path.endsWith('/order/list')) {
            // B returns a clean empty page. Recovery for A should still
            // find B's verified order in the shared response.
            if (branch == 'A') {
              capped = true;
              if (query['page'] == '2') reads.add('repeated');
              data = [forward];
            } else if (branch == null) {
              reads.add('shared');
              data = [
                if (!orderMissing) reverse,
                for (final id in ['foreign', 'unscoped'])
                  {
                    'id': id,
                    'invoice_number': 'Foreign $id',
                    if (id == 'foreign') 'branch_id': 'X',
                    'company_id': 'buyer-ct',
                    'status_code': 'ORDER_STATUS_DELIVERED',
                    'items': [
                      {'product_name': 'Foreign', 'quantity': 99},
                    ],
                  },
              ];
            }
          }
          if (path.endsWith('/order/detail/sale')) data = forward;
          if (path.endsWith('/order/detail/return')) {
            if (orderMissing) {
              reads.add('recover sender');
              expect(branch, isNull);
            }
            data = {
              ...reverse,
              'items': [
                if (orderMissing) {'product_name': 'Cement', 'quantity': 7},
              ],
            };
          }
          if (path.endsWith('/in-invoice/list') && branch == 'A') {
            data = [
              for (final id in receipts.keys)
                {
                  'id': id,
                  'branch_id': 'A',
                  'source_order_id': 'return',
                  'invoice_number': 'IN-$id',
                },
            ];
          }
          final receipt = query['in_invoice_id'];
          if (path.endsWith('/stock-detail/list') && receipt != null) {
            expect(branch, 'A');
            reads.add(receipt);
            data = [
              for (final id in receipts.keys)
                {
                  'in_invoice_id': id,
                  'branch_id': 'A',
                  'order': {'id': 'return', 'branch_id': 'B'},
                  'product_name': orderMissing ? 'Cement' : receipts[id],
                  'quantity': 0,
                  'received_quantity': id == 'r3' ? 3 : 4,
                },
              {
                'in_invoice_id': receipt,
                'branch_id': 'A',
                'order': {'id': 'return', 'branch_id': 'X'},
                'product_name': 'Foreign sender',
                'quantity': 91,
              },
            ];
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({'data': data, if (capped) 'total_count': 2}),
            ),
            200,
          );
        }),
      );
    },
  );
}
