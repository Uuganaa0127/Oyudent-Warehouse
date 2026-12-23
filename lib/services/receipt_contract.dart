import 'dart:convert';

// Remove display padding without rounding fractional stock or changing IDs.
String quantityText(Object? value) {
  final raw = value?.toString().trim() ?? '';
  if (!RegExp(r'^-?\d+\.\d+$').hasMatch(raw)) return raw;
  return raw.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

// Canonical admin-back receipt fields, shared by receiving and stock displays.
String receiptBatchNumber(Map? row) {
  for (final key in ['batch_number', 'lot_number', 'lot_no']) {
    final value = row?[key]?.toString().trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return '';
}

num receiptOriginalQuantity(Map row) {
  final quantity = num.tryParse('${row['first_quantity']}');
  if (quantity == null || !quantity.isFinite || quantity < 0) {
    throw const FormatException(
      'Анх орсон тоо ирсэнгүй. Үлдэгдлийг орлогын тоо болгон засах боломжгүй.',
    );
  }
  return quantity;
}

String? receiptResponseId(Map response) {
  final data = response['data'];
  final value = data is String
      ? data
      : data is Map
      ? data['in_invoice_id'] ?? data['id']
      : response['id'];
  final id = value?.toString().trim() ?? '';
  return id.isEmpty ? null : id;
}

class ReceiptLineInput {
  const ReceiptLineInput({
    required this.productId,
    required this.variantId,
    required this.warehouseId,
    required this.quantity,
    required this.unitCost,
    required this.netPrice,
    required this.grossPrice,
    this.batchNumber = '',
    this.expirationDate,
    this.stockId,
    this.placements = const [],
    this.includeInStockReport,
  });
  final String productId, variantId, warehouseId, batchNumber;
  final num quantity, unitCost, netPrice, grossPrice;
  final String? expirationDate, stockId;
  final bool? includeInStockReport;
  final List<Map<String, dynamic>> placements;
}

List<Map<String, dynamic>> buildReceiptItems(
  Iterable<ReceiptLineInput> rows, {
  String? branchId,
}) {
  final groups = <String, Map<String, dynamic>>{};
  final identities = <String, String>{};
  final stockIds = <String>{};
  final identitiesWithStock = <String>{};
  for (final row in rows) {
    if ([
          row.quantity,
          row.unitCost,
          row.netPrice,
          row.grossPrice,
        ].any((v) => !v.isFinite || v < 0) ||
        row.quantity == 0) {
      throw const FormatException(
        'Тоо хэмжээ эерэг, өртөг болон үнэ сөрөг биш байна.',
      );
    }
    if (row.stockId != null && !stockIds.add(row.stockId!)) {
      throw const FormatException(
        'Орлогын нэг мөрийг давхар илгээх боломжгүй.',
      );
    }
    final item = <String, dynamic>{
      if (branchId != null) 'branch_id': branchId,
      'product_id': row.productId,
      'product_variant_id': row.variantId,
      'unit_cost': row.unitCost,
      'net_unit_price': row.netPrice,
      'gross_unit_price': row.grossPrice,
      'expiration_date': row.expirationDate,
    };
    final key = jsonEncode(item);
    final identity = jsonEncode([
      row.productId,
      row.variantId,
      row.warehouseId,
      row.batchNumber.trim(),
      row.expirationDate,
    ]);
    if (identities.containsKey(identity) &&
        (identities[identity] != key ||
            row.stockId != null ||
            identitiesWithStock.contains(identity))) {
      throw const FormatException(
        'Ижил бараа, агуулах, лотын мөр давхардсан байна. Үнэ, хугацаа болон лотын дугаарыг шалгана уу.',
      );
    }
    identities[identity] = key;
    if (row.stockId != null) identitiesWithStock.add(identity);
    final group = groups.putIfAbsent(
      key,
      () => {...item, 'lines': <Map<String, dynamic>>[]},
    );
    final lines = group['lines'] as List<Map<String, dynamic>>;
    final existing = lines
        .where(
          (l) =>
              l['warehouse_id'] == row.warehouseId &&
              l['batch_number'] == row.batchNumber.trim() &&
              l['stock_id'] == row.stockId,
        )
        .firstOrNull;
    if (existing != null) {
      if (row.placements.isNotEmpty) {
        (existing.putIfAbsent(
          'placements',
          () => <Map<String, dynamic>>[],
        ) as List).addAll(row.placements);
      }
      existing['quantity'] = (existing['quantity'] as num) + row.quantity;
    } else {
      lines.add({
        'warehouse_id': row.warehouseId,
        'quantity': row.quantity,
        if (row.placements.isNotEmpty) 'placements': [...row.placements],
        'batch_number': row.batchNumber.trim(),
        if (row.stockId != null) 'stock_id': row.stockId,
        if (row.includeInStockReport != null)
          'include_in_stock_report': row.includeInStockReport,
      });
    }
  }
  return groups.values.toList();
}
