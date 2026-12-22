import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [375, 768, 1440]) {
    testWidgets(
      'One Warehouse AI entry in Бараа, review saved variants at $width',
      (t) async {
        t.view.physicalSize = Size(width.toDouble(), 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final calls = <String>[];
        await http.runWithClient(
          () async {
            await t.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: ProductsPage(
                    groups: const [],
                    warehouse: 'Local',
                    branch: 'b',
                    branches: const [
                      {'id': 'a', 'name': 'Oyudent'},
                      {'id': 'b', 'name': 'Centech'},
                    ],
                    stockFor: (p) => 0,
                    apiToken: 'test-token',
                    onReload: () async => fail('unexpected write'),
                    openWorkspace: (signedIn) async {
                      expect(signedIn, isTrue);
                      return 'pc-123';
                    },
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
            expect(find.text('Warehouse AI'), findsOneWidget);
            await t.tap(find.text('Warehouse AI'));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            expect(find.text('Бараа, хувилбар нэмэх'), findsOneWidget);
            expect(find.text('Dental sample'), findsOneWidget);
            expect(find.text('Туршилт'), findsOneWidget);
            expect(find.text('A-1'), findsOneWidget);
            expect(find.text('0001'), findsOneWidget);
            expect(find.text('0002'), findsOneWidget);
            expect(find.text('Test Brand'), findsOneWidget);
            expect(find.text('Cement'), findsOneWidget);
            expect(find.textContaining('MissingCode'), findsOneWidget);
            expect(find.text('Other supplier'), findsNothing);
            expect(calls.length, 6);
            expect(t.takeException(), isNull);
          },
          () => MockClient((r) async {
            final key = r.url.pathSegments.last;
            calls.add(key);
            http.Response reply(Object json) => http.Response.bytes(
              utf8.encode(jsonEncode(json)),
              200,
              headers: {'Content-Type': 'application/json; charset=utf-8'},
            );
            if (key == 'warehouse-pc') {
              expect(r.url.queryParameters['draft'], 'pc-123');
              expect(r.headers['X-Warehouse-PC'], '1');
              expect(r.headers.containsKey('Authorization'), isFalse);
              return reply({
                'title': 'Dental sample',
                'ref': 'A-1',
                'mnName': 'Туршилт',
                'mn': 'Тайлбар',
                'en': 'Description',
                'categoryCode': 'cat',
                'brand': 'Test Brand',
                'variants': [
                  {
                    'barCode': '0001',
                    'unitCode': 'unit',
                    'colorCode': 'MissingCode',
                    'weight': '4g',
                  },
                  {'barCode': '0002', 'unitCode': 'unit'},
                ],
              });
            }
            expect(r.method, 'GET');
            expect(r.headers['Authorization'], 'Bearer test-token');
            return reply({
              'status': 'success',
              'data': switch (key) {
                'PRODUCT_UNIT' => [
                  {'code': 'unit', 'name': 'Piece'},
                ],
                'PRODUCT_CATEGORY' => [
                  {'code': 'cat', 'name': 'Cement'},
                ],
                'list' => [
                  {'code': 'xx', 'name': 'Other supplier', 'branch_id': 'a'},
                  {'code': 'yy', 'name': 'Test Brand', 'branch_id': 'b'},
                ],
                _ => [],
              },
            });
          }),
        );
      },
    );
  }
}
