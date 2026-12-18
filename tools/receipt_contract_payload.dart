// Cross-language contract test adapter. Emits the same receipt payload builder
// used by the receiving screen; never makes a network request.
import 'dart:convert';
import 'dart:io';

import '../lib/services/receipt_contract.dart';

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join()) as Map;
  num number(dynamic v) => num.parse('$v');
  final rows = <ReceiptLineInput>[];
  for (final item in input['list'] as List) {
    for (final line in item['lines'] as List) {
      rows.add(
        ReceiptLineInput(
          productId: item['product_id'],
          variantId: item['product_variant_id'],
          warehouseId: line['warehouse_id'],
          quantity: number(line['quantity']),
          placements: List<Map<String, dynamic>>.from(line['placements'] ?? []),
          unitCost: number(item['unit_cost']),
          netPrice: number(item['net_unit_price']),
          grossPrice: number(item['gross_unit_price']),
          batchNumber: line['batch_number'] ?? '',
          stockId: (line['stock_id'] ?? '').isEmpty ? null : line['stock_id'],
          expirationDate: (item['expiration_date'] ?? '').isEmpty
              ? null
              : item['expiration_date'],
          includeInStockReport: line['include_in_stock_report'],
        ),
      );
    }
  }
  stdout.write(
    jsonEncode({
      'id': input['id'] ?? '',
      'branchId': input['branchId'],
      'invoice_number': input['invoice_number'],
      'in_invoice_date': input['in_invoice_date'],
      'list': buildReceiptItems(rows, branchId: input['branchId']),
    }),
  );
}
