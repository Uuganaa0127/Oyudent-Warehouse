import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets('Warehouse navigation and branch stock at width $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final requestedBranches = <String?>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'fixture', userName: 'Warehouse'),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Composite'), findsOneWidget);
          await tester.enterText(find.byType(TextField).first, 'Missing');
          await tester.pumpAndSettle();
          expect(find.text('Composite'), findsNothing);
          await tester.tap(find.byType(DropdownButton<String>).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Centech').last);
          await tester.pumpAndSettle();
          expect(requestedBranches, ['1', '2']);
          expect(find.text('Composite'), findsNothing);
          expect(find.text('Centech stock'), findsOneWidget);
          expect(find.text('Global reference'), findsNothing);
          await tester.tap(find.text('Орлого').last);
          await tester.pumpAndSettle();
          expect(find.text('Орлого нэмэх'), findsWidgets);
          final addReceipt = find.text('Орлого нэмэх').first;
          await tester.ensureVisible(addReceipt);
          await tester.tap(addReceipt);
          await tester.pumpAndSettle();
          expect(find.text('Орлогын баримт хадгалах'), findsOneWidget);
          await tester.tap(find.text('Хаах').last);
          await tester.pumpAndSettle();
          if (width < 480) {
            await tester.tap(find.text('Бусад'));
            await tester.pumpAndSettle();
          }
          await tester.tap(find.text('Туслах утга').last);
          await tester.pumpAndSettle();
          expect(find.text('Mongolia'), findsOneWidget);
          expect(find.text('Foreign reference'), findsNothing);
          expect(tester.takeException(), isNull);
        },
        () => MockClient((req) async {
          expect(req.headers['Authorization'], 'Bearer fixture');
          Object data = [];
          if (req.url.path.endsWith('/warehouse/locations')) {
            expect(req.url.queryParameters['branch_id'], '2');
            data = {
              'warehouses': [
                {'id': 'w', 'name': 'Main'},
              ],
              'locations': [],
              'rows': [],
            };
          }
          if (req.url.path.endsWith('/branch/ref') ||
              req.url.path.endsWith('/branch/list'))
            data = [
              {'id': 1, 'name': 'Oyudent'},
              {'id': 2, 'name': 'Centech'},
            ];
          if (req.url.path.endsWith('/product/list'))
            data = [
              {'id': 3, 'name': 'Composite', 'branch_id': 1},
              {'id': 4, 'name': 'Centech stock', 'branch_id': 2},
              {'id': 5, 'name': 'Global reference'},
            ];
          if (req.url.path.endsWith('/get-available-stocks'))
            requestedBranches.add(req.url.queryParameters['branch_id']);
          if (req.url.path.endsWith('/ref/list')) {
            expect(req.url.queryParameters['branch_id'], '2');
            data = [
              {'id': 4, 'name': 'Mongolia'},
              {'id': 5, 'name': 'Foreign reference', 'branch_id': '1'},
            ];
          }
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
          );
        }),
      );
    });
  }
}
