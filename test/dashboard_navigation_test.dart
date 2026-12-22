import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final size in const [Size(360, 740), Size(780, 780), Size(1440, 860)]) {
    testWidgets(
      'Dashboard filter and receipt shortcut at width ${size.width}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const OyudentWarehouseApp());
        await tester.pumpAndSettle();
        final theme = tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .theme;
        expect(theme?.brightness, Brightness.light);
        await http.runWithClient(
          () async {
            await tester.pumpWidget(
              MaterialApp(
                theme: theme,
                home: const WarehouseHome(token: 'fixture', userName: 'Worker'),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.textContaining('№ CT-0009'), findsOneWidget);
            await tester.tap(find.text('Бага үлдэгдэл ≤ 5'));
            await tester.pumpAndSettle();
            expect(find.text('Bulk cement'), findsNothing);
            await tester.tap(find.textContaining('№ CT-0009'));
            await tester.pumpAndSettle();
            expect(find.text('CT-0009'), findsOneWidget);
            expect(find.text('Receipt line'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
          () => MockClient((req) async {
            expect(req.method, 'GET');
            final path = req.url.path;
            Object data = [];
            if (path.endsWith('/branch/ref')) {
              data = [
                {'id': 'C', 'name': 'Centech'},
              ];
            } else if (path.endsWith('/get-available-stocks')) {
              data = [
                for (final i in [1, 2])
                  {
                    'branch_id': 'C',
                    'stock_id': 's$i',
                    'product_id': 'p$i',
                    'product_name': i == 1 ? 'Cement' : 'Bulk cement',
                    'in_invoice_id': 'r$i',
                    'invoice_number': i == 1 ? 'CT-0009' : 'CT-0010',
                    'quantity': i == 1 ? 2 : 100,
                    'unit_cost': 20000,
                  },
              ];
            } else if (path.endsWith('/in-invoice/stock-detail/list')) {
              expect(req.url.queryParameters['branch_id'], 'C');
              expect(req.url.queryParameters['in_invoice_id'], 'r1');
              data = [
                {
                  'in_invoice_id': 'r1',
                  'branch_id': 'C',
                  'product_name': 'Receipt line',
                  'quantity': 2,
                },
              ];
            } else if (path.endsWith('/box-requests')) {
              data = {'admin': true, 'requests': []};
            }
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
