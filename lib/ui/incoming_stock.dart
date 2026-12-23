part of '../main.dart';

typedef _IncomingKey = ({String product, String variant, String warehouse});

_IncomingKey _incomingKey(Map<String, dynamic> r) => (
  product: (r['product_id'] ?? '').toString(),
  variant: (r['variant_id'] ?? r['product_variant_id'] ?? '').toString(),
  warehouse: (r['warehouse_id'] ?? '').toString(),
);

Map<_IncomingKey, num> _availableByLocation(
  Iterable<Map<String, dynamic>> rows,
) {
  final sums = <_IncomingKey, num>{};
  for (final r in rows) {
    final k = _incomingKey(r);
    sums[k] = (sums[k] ?? 0) + (num.tryParse('${r['quantity']}') ?? 0);
  }
  return sums;
}

Future<List<Map<String, dynamic>>> _incomingStocks(
  OyudentApi api,
  String branch, {
  List<_Row> refs = const [],
  bool includeNumbers = false,
  Duration limit = const Duration(seconds: 30),
}) async {
  final result = await api.get(
    '/order/get-available-stocks?no_paginate=1&branch_id=${Uri.encodeQueryComponent(branch)}',
    limit: limit,
  );
  if (result['data'] is! List && result['items'] is! List)
    throw const FormatException('Үлдэгдлийн мэдээлэл дутуу ирлээ.');
  if (!_matchesBranch(result, branch, refs: refs, allowUnscoped: true)) {
    throw const FormatException('Үлдэгдлийн салбар зөрж байна.');
  }
  final rows = _asMapList(result);
  // Legacy get-available-stocks omits the branch on every row. Only
  // inherit the requested branch for that single-scope response shape.
  final inherit =
      rows.every(
        (r) => _matchesBranch(r, branch, refs: refs, allowUnscoped: true),
      ) &&
      (_matchesBranch(result, branch, refs: refs) ||
          !rows.any((r) => _matchesBranch(r, branch, refs: refs)));
  final stock = <_Row>[];
  for (final row in rows) {
    if (!_matchesBranch(row, branch, refs: refs, allowUnscoped: inherit))
      continue;
    final stockId = row['stock_id'] ?? row['stockId'];
    final qty = row['quantity'] ?? row['qty'];
    // The order endpoint may include synthetic zero-balance products with a
    // null receipt UUID. A real stock ID, including a zero balance, is kept.
    if (_orderInvoiceId(row) == '' &&
        (_amount(qty) ?? 0) == 0 &&
        _linkedId([stockId]) == null)
      continue;
    // Some API versions embed the variant instead of flattening its fields.
    // A nested record must agree with the parent stock and current branch.
    final productId = _countId(row['product_id'] ?? row['productId']);
    final variantId = _countVariantId(row);
    final nested =
        row['variant'] ?? row['product_variant'] ?? row['productVariant'];
    String reference = _variantExpiry(row);
    String nestedId = '';
    if (nested is Map &&
        _matchesBranch(nested, branch, refs: refs, allowUnscoped: true)) {
      final owner = _countId(nested['product_id'] ?? nested['productId']);
      final id = _countId(
        nested['variant_id'] ?? nested['variantId'] ?? nested['id'],
      );
      if ((owner.isEmpty || owner == productId) &&
          (id.isEmpty || variantId.isEmpty || id == variantId)) {
        nestedId = id;
        if (reference.isEmpty) reference = _lotExpiry(nested);
      }
    }
    final expiry = _lotExpiry(row);
    stock.add({
      ...row,
      if (reference.isNotEmpty) 'variant_expiration_date': reference,
      'branch_id': branch,
      if (stockId != null) 'stock_id': stockId,
      if (qty != null) 'quantity': qty,
      if (row['product_id'] == null && row['productId'] != null)
        'product_id': row['productId'],
      if (variantId.isNotEmpty || nestedId.isNotEmpty)
        'variant_id': variantId.isEmpty ? nestedId : variantId,
      if (row['warehouse_id'] == null && row['warehouseId'] != null)
        'warehouse_id': row['warehouseId'],
      if (row['warehouse_name'] == null && row['warehouseName'] != null)
        'warehouse_name': row['warehouseName'],
      if (row['barcode'] == null && row['barCode'] != null)
        'barcode': row['barCode'],
      if (row['product_name'] == null && row['productName'] != null)
        'product_name': row['productName'],
      if (expiry.isNotEmpty) 'expiration_date': expiry,
    });
  }
  return includeNumbers
      ? await _withReceiptNumbers(api, branch, refs, stock)
      : stock;
}

class _IncomingReceipt {
  const _IncomingReceipt({
    required this.branch,
    required this.location,
    required this.expected,
    required this.reference,
    this.id,
    this.before,
    this.historical = false,
  });
  final String branch, location, reference;
  final String? id;
  final bool historical;
  final Map<_IncomingKey, num> expected;
  final Map<_IncomingKey, num>? before;

  ({String text, bool confirmed}) check(List<Map<String, dynamic>> stocks) {
    final totals = _availableByLocation(
      stocks.where((r) => id == null || _orderInvoiceId(r)?.toString() == id),
    );
    if (id == null && before == null)
      return (
        text: 'Баримтыг жагсаалтаас сонгож үлдэгдлийг шалгана уу.',
        confirmed: false,
      );
    num available = 0;
    bool confirmed = expected.isNotEmpty;
    for (final e in expected.entries) {
      final current =
          (totals[e.key] ?? 0) - (id == null ? (before?[e.key] ?? 0) : 0);
      available += current;
      if (current < e.value) confirmed = false;
    }
    final received = expected.values.fold<num>(0, (s, q) => s + q);
    if (historical || id != null) {
      return (
        text: 'Баримтын тоо: $received · Одоо борлуулах үлдэгдэл: $available.',
        confirmed: confirmed,
      );
    }
    return (
      text:
          'Орлогын тоо: $received · Сонгосон бараа, агуулахын үлдэгдлийн өөрчлөлт: $available.',
      confirmed: confirmed,
    );
  }
}
