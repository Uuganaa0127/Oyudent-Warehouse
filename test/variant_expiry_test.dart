import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

typedef _Row = Map<String, dynamic>;

Future<void> _tap(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.tap(finder);
  await t.pumpAndSettle();
}

Future<void> _openCount(
  WidgetTester t, {
  required List<_Row> variants,
  required List<_Row> stock,
  List<_Row> receipts = const [],
  required Future<void> Function() check,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1280, 900);
  addTearDown(t.view.reset);
  await http.runWithClient(
    () async {
      await t.pumpWidget(
        const MaterialApp(
          home: WarehouseHome(token: 't', userName: 'Staff'),
        ),
      );
      await t.pumpAndSettle();
      await _tap(t, find.text('Тоолох').last);
      await _tap(t, find.text('Resin Kit'));
      await check();
      expect(t.takeException(), isNull);
    },
    () => MockClient((req) async {
      expect(req.method, 'GET');
      final path = req.url.path;
      http.Response data(Object body) =>
          http.Response.bytes(utf8.encode(jsonEncode({'data': body})), 200);
      if (path.endsWith('/branch/ref')) {
        return data([
          {'id': 'A', 'name': 'Centech'},
          {'id': 'B', 'name': 'Oyudent'},
        ]);
      }
      if (path.endsWith('/product/list')) {
        return data([
          {'id': 7, 'name': 'Resin Kit', 'variants': variants},
        ]);
      }
      if (path.endsWith('/get-available-stocks')) {
        return data([
          for (final row in stock)
            {
              'branch_id': 'A',
              'product_id': 7,
              'product_name': 'Resin Kit',
              'quantity': 3,
              'invoice_number': 'CT-7',
              ...row,
            },
        ]);
      }
      if (path.endsWith('/stock-detail/list')) {
        expect(req.url.queryParameters['branch_id'], 'A');
        return data(receipts);
      }
      if (path.endsWith('/warehouse/locations')) {
        return data({'warehouses': [], 'locations': [], 'rows': []});
      }
      return data([]);
    }),
  );
}

void main() {
  testWidgets('Each lot retains its own date ahead of variant metadata', (
    t,
  ) async {
    await _openCount(
      t,
      variants: [
        {'id': 1, 'name': 'Red', 'expirationDate': '2035-01-31'},
      ],
      stock: [
        {
          'stock_id': 'a',
          'variant_id': 1,
          'lot_no': 'LOT-A',
          'expiration_date': '2029-04-30T00:00:00Z',
        },
        {
          'stock_id': 'b',
          'variant_id': 1,
          'lot_no': 'LOT-B',
          'expiration_date': '0001-01-01T00:00:00Z',
          'expirationDate': '2031-10-05',
        },
      ],
      check: () async {
        expect(find.textContaining('2029-04-30'), findsOneWidget);
        expect(find.textContaining('2031-10-05'), findsOneWidget);
        expect(find.textContaining('0001-01-01'), findsNothing);
        await _tap(t, find.textContaining('LOT-B'));
        final field = find.widgetWithText(TextField, 'Дуусах огноо');
        expect(t.widget<TextField>(field).controller!.text, '2031-10-05');
        await t.enterText(find.widgetWithText(TextField, 'Тоолсон тоо'), '3');
        await _tap(t, find.text('Хадгалаад зөрүү харах'));
        expect(find.textContaining('2031-10-05'), findsWidgets);
        expect(find.textContaining('2029-04-30'), findsNothing);
      },
    );
  });

  testWidgets('Variant dates stay scoped and preserve month precision', (
    t,
  ) async {
    await _openCount(
      t,
      variants: [
        {'id': 1, 'name': 'Red', 'expirationDate': '2030-07-12T00:00:00Z'},
        {'id': 2, 'name': 'Blue', 'expiry_date': '2031-06'},
        {
          'id': 3,
          'name': 'Other',
          'branch_id': 'B',
          'expiration_date': '2040-03-27',
        },
      ],
      stock: [
        {'stock_id': 's1', 'variant_id': 1, 'expiration_date': '0001-01-01'},
      ],
      check: () async {
        expect(find.textContaining('2030-07-12'), findsOneWidget);
        expect(find.textContaining('2031-06'), findsOneWidget);
        expect(find.textContaining('2031-06-'), findsNothing);
        expect(find.textContaining('2040-03-27'), findsNothing);
        await t.enterText(find.byType(TextField), 'Red');
        await t.pumpAndSettle();
        expect(find.textContaining('2031-06'), findsNothing);
        await _tap(t, find.textContaining('Хувилбар · Red'));
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.textContaining('2030-07-12'),
          ),
          findsWidgets,
        );
        expect(
          t
              .widget<TextField>(find.widgetWithText(TextField, 'Дуусах огноо'))
              .controller!
              .text,
          isEmpty,
        );
        await t.enterText(find.widgetWithText(TextField, 'Тоолсон тоо'), '3');
        await _tap(t, find.text('Хадгалаад зөрүү харах'));
        expect(find.textContaining('2030-07-12'), findsWidgets);
      },
    );
  });

  testWidgets('Nested variant reference ignores foreign and unrelated dates', (
    t,
  ) async {
    await _openCount(
      t,
      variants: [],
      stock: [
        for (final id in [1, 2, 3, 4])
          {
            'stock_id': 'lot-$id',
            'variant_id': id,
            'variant_name': 'Shade $id',
            'productVariant': {
              'productId': 7,
              'id': id == 2 ? 1 : id,
              'branch_id': id == 3 ? 'B' : 'A',
              'expirationDate': id == 4 ? '2031-02-29' : '2030-06-0$id',
            },
          },
      ],
      check: () async {
        expect(find.textContaining('2030-06-01'), findsOneWidget);
        expect(find.textContaining('2030-06-02'), findsNothing);
        expect(find.textContaining('2030-06-03'), findsNothing);
        expect(find.textContaining('2031-02-29'), findsNothing);
        expect(
          find.textContaining('Дуусах огноо · Бүртгээгүй'),
          findsNWidgets(3),
        );
      },
    );
  });

  testWidgets(
    'A known invoice number still permits exact receipt date lookup',
    (t) async {
      _Row detail(String branch, String stock, String date) => {
        'branch_id': branch,
        'product_id': 7,
        'variant_id': 1,
        'stock_id': stock,
        'invoice_number': 'CT-7',
        'in_invoice_id': 'inv',
        'expiration_date': date,
      };
      await _openCount(
        t,
        variants: [
          {'id': 1, 'name': 'Red'},
        ],
        stock: [
          {'stock_id': 's1', 'variant_id': 1, 'in_invoice_id': 'inv'},
          {'stock_id': 's2', 'variant_id': 1, 'in_invoice_id': 'inv'},
        ],
        receipts: [
          detail('B', 's1', '2042-01-20'),
          detail('A', 's1', '2030-05-27'),
          detail('A', 's2', '2032-04-01'),
          detail('A', 's2', '2032-04-02'),
        ],
        check: () async {
          expect(find.textContaining('2030-05-27'), findsOneWidget);
          expect(find.textContaining('2042-01-20'), findsNothing);
          expect(find.textContaining('2032-04-'), findsNothing);
        },
      );
    },
  );
}
