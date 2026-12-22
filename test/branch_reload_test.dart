import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  testWidgets('dashboard loads every page and ignores a late branch response', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1320, 940);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final other = Completer<http.Response>();
    bool waiting = false;
    http.Response data(Object value) =>
        http.Response.bytes(utf8.encode(jsonEncode({'data': value})), 200);
    Future<void> choose(String label) async {
      await t.tap(find.byType(DropdownButton<String>).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text(label).last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }

    await http.runWithClient(
      () async {
        await t.pumpWidget(
          const MaterialApp(
            home: WarehouseHome(token: 'test', userName: 'user'),
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'Last');
        await t.pumpAndSettle();
        expect(find.text('Last lot'), findsOneWidget);
        expect(find.textContaining('A-17'), findsOneWidget);
        await choose('Centech');
        expect(waiting, isTrue);
        expect(find.text('Last lot'), findsNothing);
        await choose('Oyudent');
        await t.pumpAndSettle();
        expect(find.text('First lot'), findsOneWidget);
        other.complete(
          data([
            {
              'branch_id': 'B',
              'id': 'late',
              'product_name': 'Old stock',
              'quantity': 25,
              'unit_cost': 9,
              'invoice_number': 'B-01',
            },
          ]),
        );
        await t.pumpAndSettle();
        expect(find.text('First lot'), findsOneWidget);
        expect(find.text('Old stock'), findsNothing);
        expect(find.textContaining('B-01'), findsNothing);
        expect(t.takeException(), isNull);
      },
      () => MockClient((request) async {
        final uri = request.url;
        final branch = uri.queryParameters['branch_id'];
        expect(request.method, 'GET');
        if (uri.path.endsWith('/branch/ref')) {
          return data([
            {'id': 'A', 'name': 'Oyudent'},
            {'id': 'B', 'name': 'Centech'},
          ]);
        }
        expect(branch, anyOf('A', 'B'));
        if (uri.path.endsWith('/box-requests')) {
          return data({'admin': false, 'requests': []});
        }
        if (!uri.path.endsWith('/get-available-stocks')) return data([]);
        expect(uri.queryParameters['no_paginate'], '1');
        if (branch == 'B') {
          waiting = true;
          return other.future;
        }
        final last = uri.queryParameters['page'] == '2';
        return data({
          'items': [
            for (int i = last ? 17 : 1; i <= (last ? 17 : 16); i++)
              {
                'stockId': i,
                'productId': i,
                'branchID': 'A',
                'productName': i == 1
                    ? 'First lot'
                    : i == 17
                    ? 'Last lot'
                    : 'Lot $i',
                'qty': i == 17 ? 0 : 1,
                'unit_cost': 2,
                'invoice_number': 'A-$i',
              },
          ],
          'current_page': last ? 2 : 1,
          'last_page': 2,
          'total': 17,
        });
      }),
    );
  });
}
