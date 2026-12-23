import 'package:flutter_test/flutter_test.dart';
import 'package:oyudent_warehouse/services/receipt_contract.dart';

void main() {
  test(
    'Quantities omit padding, preserve fractional units and never scale counts',
    () {
      expect(quantityText('100.000'), '100');
      expect(quantityText('100.250'), '100.25');
      expect(quantityText(100.0), '100');
      expect(quantityText('0.0010'), '0.001');
      expect(quantityText('100000'), '100000');
      expect(quantityText(null), '');
    },
  );
  test('canonical batch field wins, older POS aliases remain readable', () {
    expect(
      receiptBatchNumber({'batch_number': ' LOT-1 ', 'lot_no': 'wrong'}),
      'LOT-1',
    );
    expect(
      receiptBatchNumber({'batch_number': '', 'lot_no': 'legacy'}),
      'legacy',
    );
  });
  test(
    'editing requires original receipts, not remaining saleable balance',
    () {
      expect(
        receiptOriginalQuantity({'first_quantity': '100', 'quantity': '70'}),
        100,
      );
      expect(
        () => receiptOriginalQuantity({'quantity': 70}),
        throwsFormatException,
      );
    },
  );
  test('UUID string and legacy object receipt responses are understood', () {
    expect(receiptResponseId({'data': 'receipt-id'}), 'receipt-id');
    expect(
      receiptResponseId({
        'data': {'id': 'receipt-id'},
      }),
      'receipt-id',
    );
    expect(receiptResponseId({'data': null}), isNull);
  });
  ReceiptLineInput line(
    String lot,
    num qty, {
    String? stockId,
    num cost = 10,
  }) => ReceiptLineInput(
    productId: 'p',
    variantId: 'v',
    warehouseId: 'w',
    batchNumber: lot,
    quantity: qty,
    unitCost: cost,
    netPrice: 10,
    grossPrice: 11,
    stockId: stockId,
  );
  test(
    'multiple lots remain independent and carry canonical fields and IDs',
    () {
      final items = buildReceiptItems([
        line('A', 100, stockId: 'a'),
        line('B', 20, stockId: 'b'),
      ]);
      expect(items, hasLength(1));
      final rows = items.single['lines'] as List;
      expect(rows.map((r) => r['batch_number']), ['A', 'B']);
      expect(rows.map((r) => r['stock_id']), ['a', 'b']);
      expect(rows.first.containsKey('note'), isFalse);
    },
  );
  test('new identical receipt lines sum, conflicting costs are rejected', () {
    expect(
      (buildReceiptItems([line('A', 2), line('A', 3)]).single['lines'] as List)
          .single['quantity'],
      5,
    );
    expect(
      () => buildReceiptItems([line('A', 2), line('A', 3, cost: 20)]),
      throwsFormatException,
    );
    expect(
      () => buildReceiptItems([
        line('A', 2, stockId: 'a'),
        line('B', 3, stockId: 'a'),
      ]),
      throwsFormatException,
    );
  });
}
