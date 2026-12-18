import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [360.0, 853.0, 1280.0]) {
    testWidgets(
      'Warehouse menu, warehouse creation, shelf and AI review at $width',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 810);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        Future<void> tap(String label) async {
          final f = find.text(label).last;
          await t.ensureVisible(f);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
        }

        final writes = <String>[];
        final warehouses = [
          {'id': 'w1', 'name': 'Oimon'},
          {'id': 'w2', 'name': 'River Garden'},
        ];
        final shelves = <Map<String, String>>[];
        bool imported = false;
        await http.runWithClient(
          () async {
            await t.pumpWidget(
              const MaterialApp(
                home: WarehouseHome(token: 'test-auth', userName: 'Tester'),
              ),
            );
            await t.pumpAndSettle();
            await tap('Агуулах');
            expect(find.widgetWithText(ChoiceChip, 'Oimon'), findsOneWidget);
            expect(find.text('River Garden'), findsOneWidget);
            expect(find.text('Агуулах нэмэх'), findsOneWidget);
            expect(find.text('Тавиур нэмэх'), findsOneWidget);
            expect(find.text('AI нэхэмжлэх таних'), findsOneWidget);
            await tap('River Garden');
            expect(find.text('Resin'), findsNothing);
            await tap('Oimon');
            expect(find.text('Resin'), findsOneWidget);

            await tap('Агуулах нэмэх');
            final name = find.widgetWithText(TextField, 'Агуулахын нэр');
            await t.enterText(name, 'oimon');
            await t.pumpAndSettle();
            expect(find.text('Энэ нэртэй агуулах байна.'), findsOneWidget);
            await t.enterText(name, 'New store');
            await t.enterText(
              find.widgetWithText(TextField, 'Байршил / хаяг'),
              'Test address',
            );
            await t.pumpAndSettle();
            await tap('Хадгалах');
            expect(find.text('New store'), findsOneWidget);
            expect(
              t
                  .widget<ChoiceChip>(
                    find.widgetWithText(ChoiceChip, 'New store'),
                  )
                  .selected,
              isTrue,
            );
            await tap('Тавиур нэмэх');
            await t.enterText(
              find.widgetWithText(TextField, 'Тавиурын код'),
              'BB-07',
            );
            await t.pumpAndSettle();
            await tap('Хадгалах');
            expect(shelves.single['warehouse_id'], 'new');
            await tap('AI нэхэмжлэх таних');
            expect(find.text('Kimi API түлхүүр'), findsOneWidget);
            expect(find.text('Нэхэмжлэхийн файл сонгох'), findsOneWidget);
            await t.enterText(
              find.widgetWithText(TextField, 'Kimi API түлхүүр'),
              'mock-ai-key',
            );
            await t.enterText(
              find.widgetWithText(
                TextField,
                'Эсвэл нэхэмжлэхийн текстийг оруулах',
              ),
              'PI-82, Resin, 12',
            );
            await t.pumpAndSettle();
            final importButton = find.text('Kimi рүү илгээж каталогтой тулгах');
            await t.ensureVisible(importButton);
            await t.pumpAndSettle();
            await t.tap(importButton);
            // Flush the event queue used by the streaming HTTP client before animating the review.
            await t.pump();
            await t.runAsync(() => pumpEventQueue());
            await t.pumpAndSettle();
            expect(imported, isTrue);
            expect(
              find.textContaining('Нэхэмжлэх шалгах · PI-82'),
              findsOneWidget,
            );
            expect(writes, ['warehouse', 'shelf']);
            expect(t.takeException(), isNull);
          },
          () => MockClient((r) async {
            if (r.url.host == 'api.moonshot.ai') {
              expect(r.url.path, '/v1/chat/completions');
              expect(r.headers['Authorization'], 'Bearer mock-ai-key');
              expect(utf8.decode(r.bodyBytes), contains('PI-82, Resin, 12'));
              imported = true;
              final parsed = jsonEncode({
                'invoice_number': 'PI-82',
                'currency': 'MNT',
                'items': [
                  {'name': 'Resin', 'quantity': 12, 'unit_cost': 100},
                ],
              });
              final packet = jsonEncode({
                'choices': [
                  {
                    'delta': {'content': parsed},
                  },
                ],
              });
              return http.Response('data: $packet\n\ndata: [DONE]\n\n', 200);
            }
            expect(r.headers['Authorization'], 'Bearer test-auth');
            final path = r.url.path;
            Object data = [];
            if (r.method == 'POST') {
              final body = jsonDecode(utf8.decode(r.bodyBytes));
              if (path.endsWith('/warehouse/')) {
                expect(body, {
                  'id': '',
                  'name': 'New store',
                  'address': 'Test address',
                  'code': '',
                });
                warehouses.add({'id': 'new', 'name': 'New store'});
                writes.add('warehouse');
              } else {
                expect(path, endsWith('/warehouse/locations'));
                expect(body, {
                  'kind': 'save',
                  'warehouse_id': 'new',
                  'code': 'BB-07',
                });
                shelves.add({
                  'id': 'place',
                  'warehouse_id': 'new',
                  'code': 'BB-07',
                });
                writes.add('shelf');
              }
            } else if (path.endsWith('/branch/ref')) {
              data = [
                {'id': 'b', 'name': 'Oyudent'},
              ];
            } else if (path.endsWith('/warehouse/locations')) {
              expect(r.url.queryParameters['branch_id'], 'b');
              data = {
                'warehouses': warehouses,
                'locations': shelves,
                'history': [],
                'rows': [
                  {
                    'warehouse_id': 'w1',
                    'stock_id': 's',
                    'warehouse': 'Oimon',
                    'product': 'Resin',
                    'qty': '2.000',
                  },
                ],
              };
            }
            return http.Response.bytes(
              utf8.encode(jsonEncode({'status': 'success', 'data': data})),
              200,
            );
          }),
        );
      },
    );
  }
}
