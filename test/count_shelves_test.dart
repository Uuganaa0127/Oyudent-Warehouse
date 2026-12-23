import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final valid in [true, false]) {
    testWidgets(
      'Shelf readings stay separate, send one complete lot · matches $valid',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(valid ? 1280 : 360, 820);
        addTearDown(t.view.reset);
        final posts = <List<dynamic>>[];
        final approve = find.text('Батлуулахаар илгээх');
        Future<void> tap(Finder f) async {
          await t.tap(f);
          await t.pumpAndSettle();
        }

        Future<void> code(String s) async {
          await t.enterText(find.byType(TextField), s);
          await t.testTextInput.receiveAction(TextInputAction.search);
          await t.pumpAndSettle();
        }

        Future<void> record(String qty, String expiry) async {
          await t.enterText(find.widgetWithText(TextField, 'Тоолсон тоо'), qty);
          await t.enterText(
            find.widgetWithText(TextField, 'Дуусах огноо'),
            expiry,
          );
          await t.pumpAndSettle();
          await tap(find.text('Хадгалаад зөрүү харах'));
        }

        bool enabled() =>
            t
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Батлуулахаар илгээх'),
                )
                .onPressed !=
            null;
        bool down = false;
        await http.runWithClient(
          () async {
            await t.pumpWidget(
              const MaterialApp(
                home: WarehouseHome(token: 't', userName: 'Staff'),
              ),
            );
            await t.pumpAndSettle();
            await tap(find.text('Тоолох').last);
            expect(find.text('0 / 2 тоолсон'), findsOneWidget);
            expect(find.text('Cement'), findsOneWidget);
            expect(find.textContaining('Хувилбар · A2'), findsNothing);
            expect(find.textContaining('1 хувилбар · 2 мөр'), findsOneWidget);
            await tap(find.text('Cement'));
            expect(find.textContaining('Хувилбар · A2'), findsNWidgets(2));
            expect(find.textContaining('Тавиур A-11 · 4 ш'), findsOneWidget);
            expect(find.textContaining('Тавиур B-12 · 6 ш'), findsOneWidget);
            expect(find.textContaining('Foreign'), findsNothing);
            expect(
              find.textContaining('Дуусах огноо · 2031-03'),
              findsNWidgets(2),
            );
            await code('123456');
            expect(find.text('Тавиур, лот сонгох'), findsOneWidget);
            await tap(find.textContaining('Тавиур A-11 · 4 ш').last);
            await record('3', '2031-03');
            expect(enabled(), isFalse);
            expect(posts, isEmpty);
            if (!valid) {
              expect(find.text('Зөвхөн CSV'), findsOneWidget);
              await tap(find.text('Тоолох'));
              expect(
                find.textContaining('агуулахын үлдэгдэлтэй зөрсөн'),
                findsNWidgets(2),
              );
              return;
            }
            expect(
              find.textContaining('Бусад тавиураа тоолно'),
              findsOneWidget,
            );
            await t.pageBack();
            await t.pumpAndSettle();
            down = true;
            await tap(find.text('Тоолох').last);
            expect(
              find.textContaining('Өмнөх тооллогын ноорог'),
              findsOneWidget,
            );
            down = false;
            await tap(find.text('Дахин оролдох'));
            expect(find.text('1 / 2 тоолсон'), findsOneWidget);
            await code('loc-b');
            expect(find.text('0 / 1 тоолсон'), findsOneWidget);
            expect(find.textContaining('A-11'), findsNothing);
            await code('123456');
            await record('8', '2031-05');
            expect(enabled(), isFalse);
            expect(
              find.textContaining('Нэг лотын дуусах огноо зөрж'),
              findsNWidgets(2),
            );
            expect(posts, isEmpty);
            await tap(find.text('Засах').first);
            await record('8', '2031-03');
            expect(enabled(), isTrue);
            await tap(approve);
            final sent = posts.single.single;
            expect(sent['stock_id'], 'lot');
            expect(sent['expected'], 10);
            expect(sent['counted'], 11);
            expect(sent['expiration_date'], '2031-03');
            expect(sent.containsKey('location_id'), isFalse);
            expect(find.text('Хянах тооллого алга.'), findsOneWidget);
            expect(t.takeException(), isNull);
          },
          () => MockClient((req) async {
            final path = req.url.path;
            http.Response data(Object d) =>
                http.Response.bytes(utf8.encode(jsonEncode({'data': d})), 200);
            if (req.method == 'POST') {
              expect(path, endsWith('/warehouse/counts'));
              expect(req.url.queryParameters['branch_id'], 'branch');
              posts.add(jsonDecode(utf8.decode(req.bodyBytes)) as List);
              return data({'id': 1});
            }
            if (path.endsWith('/branch/ref'))
              return data([
                {'id': 'branch', 'name': 'Centech'},
                {'id': 'other', 'name': 'Oyudent'},
              ]);
            if (path.endsWith('/get-available-stocks'))
              return data([
                {
                  'stock_id': 'lot',
                  'branch_id': 'branch',
                  'quantity': valid ? 10 : 9,
                  'product_id': 7,
                  'warehouse_id': 'wh',
                  'variant_id': 'v',
                  'product_name': 'Cement',
                  'variant_name': 'A2',
                  'barcode': '123456',
                  'invoice_number': 'INV-1',
                },
              ]);
            if (path.endsWith('/warehouse/locations')) {
              expect(req.url.queryParameters['branch_id'], 'branch');
              if (down) return http.Response('', 503);
              return data({
                'warehouses': [
                  {'id': 'wh', 'name': 'Main', 'branch_id': 'branch'},
                ],
                'locations': [
                  {'id': 'loc-a', 'warehouse_id': 'wh', 'code': 'A-11'},
                  {'id': 'loc-b', 'warehouse_id': 'wh', 'code': 'B-12'},
                  {
                    'id': 'loc-x',
                    'warehouse_id': 'wh',
                    'code': 'Foreign',
                    'branch_id': 'other',
                  },
                ],
                'rows': [
                  {
                    'stock_id': 'lot',
                    'warehouse_id': 'wh',
                    'location_id': 'loc-a',
                    'qty': '4.00',
                    'expiryDate': '2031-03',
                    'branch_id': 'branch',
                  },
                  {
                    'stock_id': 'lot',
                    'warehouse_id': 'wh',
                    'location_id': 'loc-b',
                    'qty': 6,
                    'expiration_date': '2031-03',
                    'branch_id': 'branch',
                  },
                  {
                    'stock_id': 'lot',
                    'warehouse_id': 'wh',
                    'location_id': 'loc-x',
                    'qty': 88,
                    'branch_id': 'other',
                  },
                  {
                    'stock_id': 'lot',
                    'warehouse_id': 'wh',
                    'location_id': 'loc-a',
                    'qty': 88,
                    'branch_id': 'other',
                  },
                ],
              });
            }
            return data([]);
          }),
        );
      },
    );
  }
}
