import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/oyudent_api.dart';

void main() {
  testWidgets('Changing branches scopes dashboard, bell and receiving search', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1320, 940);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final seen = <String>[];
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await http.runWithClient(
      () async {
        await t.pumpWidget(
          const MaterialApp(
            home: WarehouseHome(token: 'test', userName: 'user'),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Stock A'), findsOneWidget);
        expect(find.textContaining('O-008'), findsOneWidget);
        seen.clear();
        await tap(find.byType(DropdownButton<String>).first);
        await tap(find.text('Centech').last);
        expect(find.text('Stock B'), findsOneWidget);
        expect(find.textContaining('№ CT-33'), findsOneWidget);
        expect(find.textContaining('O-008'), findsNothing);
        expect(find.textContaining('Foreign'), findsNothing);
        expect(find.text('Stock A'), findsNothing);
        expect(find.text('₮200'), findsOneWidget);
        if (OyudentApi.inboxEnabled) {
          await tap(find.byTooltip('Барааны хүсэлтүүд'));
          expect(find.text('Box B'), findsOneWidget);
          expect(find.text('Box A'), findsNothing);
          await tap(find.text('Хаах').last);
          expect(seen.where((s) => s == 'box-requests:B'), isNotEmpty);
        }
        await tap(find.text('Орлого').last);
        await tap(find.byTooltip('Салбарын үлдэгдэл хайх'));
        expect(find.text('Stock B'), findsOneWidget);
        expect(find.text('Stock A'), findsNothing);
        expect(find.textContaining('Foreign'), findsNothing);
        expect(seen.where((s) => s == 'get-available-stocks:B'), hasLength(2));
        expect(
          seen.every((s) => s.endsWith(':B')),
          isTrue,
          reason: seen.toString(),
        );
        expect(t.takeException(), isNull);
      },
      () => MockClient((request) async {
        final path = request.url.path;
        final branch = request.url.queryParameters['branch_id'];
        expect(request.method, 'GET');
        if (!path.endsWith('/branch/ref'))
          seen.add('${request.url.pathSegments.last}:$branch');
        Object data = [];
        if (path.endsWith('/branch/ref')) {
          data = [
            {'id': 'A', 'name': 'Oyudent'},
            {'id': 'B', 'name': 'Centech'},
          ];
        } else if (path.endsWith('/product/list')) {
          data = [
            {
              'id': 3,
              'name': 'Foreign global catalog',
              'invoice_number': 'Foreign receipt',
            },
            {
              'id': 2,
              'name': 'Catalog only',
              'invoice_number': 'Foreign source',
            },
          ];
        } else if (path.endsWith('/get-available-stocks')) {
          data = [
            {
              'id': 1,
              'branchId': 'A',
              'product_id': 1,
              'product_name': 'Stock A',
              'quantity': 6,
              'unit_cost': 123,
              'in_invoice_id': 'shared',
            },
            {
              'id': 2,
              'branch': {'id': 'B'},
              'product_id': 2,
              'product_name': 'Stock B',
              'quantity': 2,
              'unit_cost': 100,
              'inInvoiceId': 'shared',
            },
            {
              'branch_id': 'B',
              'branch_name': 'Oyudent',
              'product_name': 'Foreign name',
              'quantity': 9,
            },
            {'product_name': 'Foreign unscoped', 'quantity': 5},
          ];
        } else if (path.endsWith('/in-invoice/list')) {
          data = [
            {'id': 'shared', 'branch_id': 'A', 'invoice_number': 'O-008'},
            {
              'id': 'shared',
              'branch_name': 'Centech',
              'in_invoice_number': 'CT-33',
            },
          ];
        } else if (path.endsWith('/box-requests')) {
          data = {
            'admin': true,
            'requests': [
              for (final id in ['A', 'B'])
                {
                  'branch': id,
                  'id': id == 'A' ? 1 : 2,
                  'state': 'pending',
                  'worker': 'worker',
                  'fields': {'name': 'Box $id'},
                },
            ],
          };
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode({'data': data})),
          200,
        );
      }),
    );
  });
}
