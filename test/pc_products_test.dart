import 'package:oyudent_warehouse/services/product_tools.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [375, 768, 1440]) {
    testWidgets('Integrated Бараа draft and variants at $width', (t) async {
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
                  tools: const ProductTools('b'),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(find.text('Warehouse AI'), findsNothing);
          await t.tap(find.text('Saved draft'));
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
          expect(calls.length, 7);
          expect(find.text('Зураг, бичвэрээс бөглөх'), findsOneWidget);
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
            expect(r.url.queryParameters['branch'], 'b');
            final payload = jsonDecode(r.body);
            if (payload['action'] == 'products')
              return reply({
                'pc': {'ai': false},
                'records': [
                  {'title': 'Saved draft', 'id': 'pc-123'},
                ],
              });
            expect(payload['action'], 'draft');
            expect(payload['id'], 'pc-123');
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
    });
  }
  for (final width in [360, 1280]) {
    testWidgets('PC form fills blank fields without a live request at $width', (
      t,
    ) async {
      t.view.physicalSize = Size(width.toDouble(), 790);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final actions = <String>[];
      await http.runWithClient(
        () async {
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: ProductsPage(
                  groups: const [],
                  warehouse: 'Офлайн',
                  branch: '',
                  branches: const [],
                  stockFor: (_) => 0,
                  apiToken: '',
                  onReload: () async => fail('live write'),
                  tools: const ProductTools(''),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          await t.tap(find.text('Бараа нэмэх'));
          await t.pumpAndSettle();
          expect(find.text('Бараа хадгалах'), findsNothing);
          Finder field(String label) => find.byWidgetPredicate(
            (widget) =>
                widget is TextField && widget.decoration?.labelText == label,
          );
          final title = field('Барааны нэр *');
          await t.enterText(title, 'Manual title');
          await t.tap(find.text('Зураг, бичвэрээс бөглөх'));
          await t.pumpAndSettle();
          final source = field('Эх бичвэр');
          await t.ensureVisible(source);
          await t.enterText(source, 'REF 00017');
          final fill = find.text('Хоосон талбар бөглөх');
          await t.ensureVisible(fill);
          await t.pumpAndSettle();
          await t.tap(fill);
          await t.pumpAndSettle();
          expect(find.text('Manual title'), findsOneWidget);
          expect(find.text('00017'), findsOneWidget);
          expect(find.text('0123456789123'), findsOneWidget);
          expect(find.text('Вэбээс хайх'), findsNothing);
          expect(find.text('AI орчуулга'), findsNothing);
          await t.tap(find.text('Ноорог хадгалах'));
          await t.pumpAndSettle();
          expect(actions, ['products', 'labelFields', 'save', 'products']);
          expect(t.takeException(), isNull);
        },
        () => MockClient((r) async {
          expect(r.url.path, '/warehouse-pc');
          expect(r.headers.containsKey('Authorization'), isFalse);
          final data = jsonDecode(utf8.decode(r.bodyBytes));
          final action = data['action'] as String;
          actions.add(action);
          if (action == 'save') {
            expect(data['title'], 'Manual title');
            expect(data['ref'], '00017');
            expect(data['variants'].single['barCode'], '0123456789123');
          }
          return http.Response(
            jsonEncode(switch (action) {
              'products' => {
                'records': [],
                'pc': {'ai': false, 'internet': false},
              },
              'labelFields' => {
                'title': 'Ignored',
                'ref': '00017',
                'barcode': '0123456789123',
                'brand': 'Cement tools',
              },
              'save' => {'id': 'd'},
              _ => fail(action),
            }),
            200,
          );
        }),
      );
    });
  }
}
