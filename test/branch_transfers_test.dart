import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [360.0, 1360.0]) {
    testWidgets(
      'Invoice and product comparison isolates both directions at $width',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 770);
        addTearDown(t.view.reset);
        await t.pumpWidget(const OyudentWarehouseApp());
        await t.pumpAndSettle();
        final theme = t.widget<MaterialApp>(find.byType(MaterialApp)).theme;
        var report = true;
        final details = <String>[];
        Future<void> tap(Finder f) async {
          await t.ensureVisible(f);
          await t.tap(f);
          await t.pumpAndSettle();
        }

        await http.runWithClient(
          () async {
            await t.pumpWidget(
              MaterialApp(
                theme: theme,
                home: const WarehouseHome(token: 'fixture', userName: 'Tester'),
              ),
            );
            await t.pumpAndSettle();
            await tap(find.byKey(const ValueKey('compare-branches')));
            await tap(find.text('Нэхэмжлэх'));
            expect(details, ['B']);
            expect(find.text('OUT-12'), findsOneWidget);
            expect(find.text('OUT-17'), findsOneWidget);
            expect(find.textContaining('Орлого № IN-53'), findsOneWidget);
            expect(
              find.textContaining('2 нэхэмжлэх · 3 мөр · 7 ш · ₮1,200'),
              findsOneWidget,
            );
            expect(find.textContaining('Foreign'), findsNothing);
            await tap(find.text('Бараа'));
            expect(find.text('Tray'), findsOneWidget);
            expect(find.text('A1'), findsOneWidget);
            expect(find.text('Resin'), findsOneWidget);
            await t.enterText(find.byType(TextField), 'LOT-B1');
            await t.pumpAndSettle();
            expect(find.text('Tray'), findsOneWidget);
            expect(find.text('Resin'), findsNothing);
            expect(
              find.textContaining('1 нэхэмжлэх · 1 мөр · 4 ш · ₮700'),
              findsOneWidget,
            );
            await tap(find.text('Tray'));
            expect(find.text('OUT-17'), findsOneWidget);
            expect(find.text('Tray'), findsOneWidget);
            expect(find.textContaining('Foreign'), findsNothing);
            await t.pageBack();
            await t.pumpAndSettle();
            await tap(find.byTooltip('Хайлт арилгах'));
            await tap(find.byTooltip('Шилжүүлгийн чиглэл'));
            await tap(find.text('Oyudent → Centech').last);
            expect(find.text('Tray'), findsNothing);
            expect(find.text('Resin'), findsOneWidget);
            await tap(find.text('Нэхэмжлэх'));
            await tap(find.text('OUT-12'));
            expect(find.text('Resin'), findsOneWidget);
            expect(find.text('A1'), findsOneWidget);
            expect(find.textContaining('Foreign'), findsNothing);
            await t.pageBack();
            await t.pumpAndSettle();
            report = false;
            await tap(find.byTooltip('Шинэчлэх'));
            expect(find.text('ALT-1'), findsOneWidget);
            expect(find.textContaining('Орлого № RECEIVED-8'), findsOneWidget);
            expect(find.textContaining('Ceramic'), findsOneWidget);
            expect(
              find.textContaining('1 нэхэмжлэх · 1 мөр · 7 ш'),
              findsOneWidget,
            );
            expect(find.textContaining('Foreign'), findsNothing);
            expect(t.takeException(), isNull);
          },
          () => MockClient((r) async {
            final path = r.url.path;
            final branch = r.url.queryParameters['branch_id'];
            expect(r.method, 'GET');
            Object data = [];
            if (path.endsWith('/branch/ref'))
              data = [
                {'id': 'A', 'name': 'Oyudent', 'company_id': 'CO-A'},
                {'id': 'B', 'name': 'Centech', 'company_id': 'CO-B'},
                {'id': 'X', 'name': 'Other'},
              ];
            if (path.endsWith('/internal-transfer/list')) {
              if (!report) return http.Response('{}', 404);
              data = [
                {
                  'from_branch_id': 'A',
                  'to_branch_id': 'B',
                  'order_id': 'o1',
                  'invoice_number': 'OUT-12',
                  'receiving_invoice_number': 'IN-53',
                  'items': [
                    {'productName': 'Resin', 'qty': 1, 'grossLineAfter': 200},
                    {
                      'product': {'name': 'A1'},
                      'qty': 2,
                      'gross_line_total': 300,
                    },
                    {
                      'product_name': 'Foreign item',
                      'qty': 100,
                      'branch_id': 'X',
                    },
                    {
                      'product_name': 'Foreign link',
                      'order_id': 'mismatch',
                      'qty': 90,
                    },
                  ],
                },
                {
                  'sourceBranchId': 'B',
                  'destinationBranchId': 'A',
                  'orderId': 'o2',
                  'invoiceNumber': 'OUT-17',
                },
                {
                  'from_branch_id': 'X',
                  'to_branch_id': 'A',
                  'invoice_number': 'Foreign receipt',
                },
                {
                  'from_branch_id': 'A',
                  'to_branch_id': 'B',
                  'direction_label': 'Centech → Oyudent',
                  'invoice_number': 'Foreign direction',
                },
              ];
            }
            if (path.endsWith('/order/detail/o2')) {
              expect(branch, 'B');
              details.add(branch!);
              data = {
                'branch_id': 'B',
                'id': 'o2',
                'invoice_number': 'OUT-17',
                'items': [
                  {
                    'product_name': 'Tray',
                    'quantity': 4,
                    'gross_line_after': 700,
                    'batch_number': 'LOT-B1',
                  },
                  {'branch_id': 'X', 'product_name': 'Foreign order'},
                ],
              };
            }
            if (path.endsWith('/stock-detail/list')) {
              expect(branch, 'B');
              expect(r.url.queryParameters['in_invoice_id'], 'r3');
              data = [
                {
                  'product_name': 'Ceramic',
                  'quantity': 1,
                  'first_quantity': 7,
                  'in_invoice_id': 'r3',
                  'invoice_number': 'RECEIVED-8',
                  'branch_id': 'B',
                },
                {
                  'product_name': 'Foreign product',
                  'in_invoice_id': 'r4',
                  'branch_id': 'B',
                },
                {
                  'product_name': 'Foreign stock',
                  'in_invoice_id': 'r3',
                  'branch_id': 'A',
                },
              ];
            }
            if (path.endsWith('/order/list')) {
              expect(branch, anyOf('A', 'B'));
              data = [
                if (!report)
                  {
                    'id': 'o3',
                    'branch_id': 'A',
                    'company_id': 'CO-B',
                    'status_code': 'ORDER_STATUS_DELIVERED',
                    'invoice_number': 'ALT-1',
                    'receiving_invoice_id': 'r3',
                  },
                {
                  'id': 'o4',
                  'branch_id': 'A',
                  'company_name': 'Centech Clinic',
                  'status_code': 'ORDER_STATUS_DELIVERED',
                  'invoice_number': 'Foreign buyer',
                },
                {
                  'id': 'o5',
                  'branch_id': 'A',
                  'company_id': 'CO-B',
                  'status_code': 'ORDER_STATUS_CANCELLED',
                  'invoice_number': 'Foreign cancellation',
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
      },
    );
  }
}
