import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/oyudent_api.dart';

class _Api extends OyudentApi {
  _Api() : super('test');
  Map<String, dynamic>? saved;
  @override
  Future<Map<String, dynamic>> get(
    String path, {
    String stage = '',
    Duration limit = Duration.zero,
    bool allowPartial = false,
  }) async {
    expect(path, '/warehouse/locations?branch_id=branch');
    return {
      'data': {
        'warehouses': [
          {'id': 'w', 'name': 'River'},
        ],
        'locations': [
          {'id': 'a', 'warehouse_id': 'w', 'code': 'A-01'},
        ],
        'rows': [
          {
            'warehouse_id': 'w',
            'warehouse': 'River',
            'product': 'Resin',
            'stock_id': 's',
            'code': 'A-01',
            'location_id': 'a',
            'qty': '10.000',
            'barcode': '12345',
          },
        ],
        'history': [],
      },
    };
  }

  @override
  Future<Map<String, dynamic>> counts(
    String branch, {
    String? id,
    List<Map<String, dynamic>>? rows,
  }) async {
    saved = rows!.single;
    return {
      'data': {'id': 1},
    };
  }

  @override
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> payload,
  ) async {
    saved = payload;
    return {'status': 'success'};
  }
}

void main() {
  test(
    'pick plan respects FIFO, warns for earlier expiry and reports shortages',
    () {
      final items = [
        for (final q in [4, 5])
          {'variant_id': 'v', 'warehouse_id': 'w', 'quantity': q},
      ];
      final rows = [
        for (final i in [2, 1, 3])
          {
            'variant_id': 'v',
            'warehouse_id': i == 3 ? 'other' : 'w',
            'qty': '3',
            'code': 'A-$i',
            'pick_rank': i,
            'expiration_date': i == 2 ? '2027-01-01' : '2028-01-01',
            'batch_number': 'lot$i',
          },
      ];
      final plan = shelfPickPlan(rows, items);
      expect(plan.first['warning'], contains('lot2'));
      expect(plan.where((p) => p['missing'] == true).single['take'], 3);
      expect(plan.where((p) => p['code'] == 'A-3'), isEmpty);
    },
  );
  testWidgets('barcode search and count send expected balance', (tester) async {
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        home: ShelfPage(api: api, branch: 'branch'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Resin'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.pumpAndSettle();
    expect(find.text('Resin'), findsNothing);
    await tester.enterText(find.byType(TextField), '12345');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тоолох'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shelf-qty')), '8');
    await tester.enterText(
      find.widgetWithText(TextField, 'Дуусах огноо'),
      '2029-9',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Хадгалах'));
    await tester.pumpAndSettle();
    expect(api.saved?['counted'], '8');
    expect(api.saved?['expected'], '10.000');
    expect(api.saved?['location_id'], 'a');
    expect(api.saved?['expiration_date'], '2029-09');
    expect(tester.takeException(), isNull);
  });
}
