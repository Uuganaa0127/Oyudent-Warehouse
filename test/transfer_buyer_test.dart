import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  for (final ambiguous in [false, true]) {
    testWidgets(
      'Match billing customers independently of shared branch owner, ambiguous $ambiguous',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(1280, 900);
        addTearDown(t.view.reset);
        var readBuyers = false;
        final branches = [
          for (final site in [('A', 'Оюудент'), ('B', 'Сэнтех')])
            {
              'id': site.$1,
              'name': site.$2,
              'company_name': 'Oyudent',
              'company_id': 'shared-owner',
            },
        ];
        final buyers = [
          {'id': 'oy', 'name': 'Oyudent LLC', 'register_number': '101'},
          {'id': 'ct', 'name': 'Сэн-Тех ХХК', 'registerNumber': '202'},
          {'id': 'clinic', 'name': 'Centech Clinic', 'register_number': '303'},
          if (ambiguous)
            {'id': 'dup', 'name': 'Centech LLC', 'register_number': '404'},
        ];
        final orders = [
          for (final fields in <Map<String, dynamic>>[
            {'id': 'by-id', 'company_id': 'ct'},
            {
              'id': 'by-reg',
              'company': {'registerNumber': '202'},
            },
            {'id': 'by-name', 'company_name': 'CenTech L.L.C.'},
            {'id': 'bad-clinic', 'company_name': 'Centech Clinic'},
            {
              'id': 'bad-reg',
              'company_id': 'ct',
              'company_register_number': '101',
            },
            {'id': 'bad-owner', 'company_id': 'shared-owner'},
            {
              'id': 'bad-name',
              'company_id': 'ct',
              'company_name': 'Centech Clinic',
            },
            {'id': 'bad-id', 'company_id': 'clinic', 'company_name': 'Centech'},
            {
              'id': 'bad-nested',
              'company_id': 'ct',
              'company': {'id': 'clinic'},
            },
            {'id': 'reverse', 'branch_id': 'B', 'companyId': 'oy'},
          ])
            {
              'branch_id': 'A',
              'status_code': 'ORDER_STATUS_DELIVERED',
              'invoice_number': 'INV-${fields["id"]}',
              'items': [
                {'product_name': 'Stock ${fields["id"]}', 'quantity': 1},
              ],
              ...fields,
            },
        ];

        await http.runWithClient(
          () async {
            await t.pumpWidget(
              const MaterialApp(
                home: WarehouseHome(token: 'fixture', userName: 'Staff'),
              ),
            );
            await t.pumpAndSettle();
            await t.tap(find.byKey(const ValueKey('compare-branches')));
            await t.pumpAndSettle();
            await t.tap(find.text('Нэхэмжлэх'));
            await t.pumpAndSettle();
            expect(readBuyers, isTrue);
            expect(find.text('INV-reverse'), findsOneWidget);
            expect(find.textContaining('INV-bad'), findsNothing);
            for (final key in ['id', 'reg', 'name']) {
              expect(
                find.text('INV-by-$key'),
                ambiguous ? findsNothing : findsOneWidget,
              );
            }
            expect(t.takeException(), isNull);
          },
          () => MockClient((req) async {
            expect(req.method, 'GET');
            final path = req.url.path;
            Object data = [];
            if (path.endsWith('/branch/ref')) data = branches;
            if (path.endsWith('/company/ref')) {
              readBuyers = true;
              data = buyers;
            }
            if (path.endsWith('/order/list')) data = orders;
            if (path.contains('/order/detail/')) {
              data = orders.singleWhere(
                (o) => o['id'] == req.url.pathSegments.last,
              );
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
