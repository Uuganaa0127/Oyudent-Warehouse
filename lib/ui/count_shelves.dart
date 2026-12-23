part of '../main.dart';

// The location API describes how one receipt balance is distributed. Location
// rows cannot be joined by barcode alone because two lots can share a barcode.
Object? _countStockKey(_Row row) =>
    row['stock_id'] ?? row['stockId'] ?? row['stockID'] ?? row['id'];

String _countVariantId(_Row row) => _countId(
  row['variant_id'] ??
      row['product_variant_id'] ??
      row['variantId'] ??
      row['productVariantId'],
);

String _countLocation(_StockLine line) => _countId(
  line.product.apiStock?['location_id'] ?? line.product.apiStock?['locationId'],
);

String _countAddress(_StockLine line) => _joinFields([
  line.place,
  if (line.shelf.isNotEmpty)
    line.shelf == 'Оноогоогүй' ? line.shelf : 'Тавиур ${line.shelf}',
]);

String _countVariant(_StockLine line) {
  final r = line.product.apiStock ?? const <String, dynamic>{};
  final parts = {
    if (line.variant.isNotEmpty) line.variant,
    if (r['weight'] != null && '${r['weight']}'.trim().isNotEmpty)
      '${r['weight']}',
  };
  if (parts.isNotEmpty) return parts.join(' · ');
  final code = _linkedId([
    r['variant_code'],
    r['variantCode'],
    r['variant_ref'],
    r['variant_sku'],
  ]);
  if (code != null) return code;
  if (_countVariantId(r).isEmpty) return '';
  return line.product.barcode.isNotEmpty
      ? line.product.barcode
      : _countVariantId(r);
}

typedef _CountPlacement = ({List<_Row> rows, String? issue});

class _CountShelves {
  final stock = <_Row>[];
  final _stockOccurrences = <String, int>{};
  final _byStock = <String, List<_Row>>{};
  final _warehouses = <String, String>{};
  final _codes = <(String, String), String>{};

  _CountShelves(_OperationsHub hub, _ShelfData? shelfData) {
    for (final row in hub.stock) {
      if (!_matchesBranch(row, hub.branchId, refs: hub.branches)) continue;
      stock.add(row);
      final key = _countId(_countStockKey(row));
      _stockOccurrences[key] = (_stockOccurrences[key] ?? 0) + 1;
    }
    if (shelfData == null) return;
    for (final w in shelfData.warehouses) {
      _warehouses['${w['id']}'] = '${w['name']}';
    }
    for (final p in shelfData.places) {
      _codes[('${p['warehouse_id']}', '${p['id']}')] = '${p['code']}';
    }
    for (final row in shelfData.rows) {
      final key = _countId(row['stock_id']);
      if (key.isNotEmpty) (_byStock[key] ??= []).add(row);
    }
  }

  _CountPlacement split(_Row row) {
    final key = _countId(_countStockKey(row));
    const invalid = 'Үлдэгдлийн ID тодорхойгүй';
    const conflict = 'Тавиур, үлдэгдлийн мэдээлэл зөрсөн';
    if (key.isEmpty || _stockOccurrences[key] != 1)
      return (rows: [row], issue: invalid);
    final rows = _byStock[key];
    if (rows == null || rows.isEmpty) return (rows: [row], issue: null);
    final places = <String>{};
    final split = <_Row>[];
    final expected = _amount(row['quantity']);
    num total = 0;
    final first = rows.first;
    for (final place in rows) {
      final loc = _countId(place['location_id']);
      final warehouse = _countId(place['warehouse_id']);
      final code = _codes[(warehouse, loc)];
      final qty = _amount(place['qty']);
      if (qty == null ||
          !_sameStockFields(row, place) ||
          !_sameStockFields(first, place) ||
          !places.add(loc) ||
          (loc.isNotEmpty && code == null)) {
        // Inconsistent copies of the same shelf/lot must never multiply the
        // inventory or become eligible for a full-balance adjustment.
        return (rows: [row], issue: conflict);
      }
      total += qty;
      final variant = _countVariantId(place);
      final number = _invoiceNumber(place);
      final shelfExpiry = _lotExpiry(place);
      split.add({
        ...row,
        if (_lotExpiry(row).isEmpty && shelfExpiry.isNotEmpty)
          'expiration_date': shelfExpiry,
        'quantity': qty,
        'warehouse_id': warehouse,
        'warehouse_name': _warehouses[warehouse] ?? row['warehouse_name'],
        'location_id': loc.isEmpty ? null : loc,
        'shelf_label': code ?? 'Оноогоогүй',
        if (_countVariantId(row).isEmpty && variant.isNotEmpty)
          'variant_id': variant,
        if (_invoiceNumber(row).isEmpty && number.isNotEmpty)
          'invoice_number': number,
        for (final field in const [
          'product_id',
          'barcode',
          'variant_name',
          'color_name',
          'size_name',
          'unit_name',
          'weight',
          'batch_number',
        ])
          if ((row[field] ?? '').toString().trim().isEmpty &&
              place[field] != null)
            field: place[field],
      });
    }
    return (
      rows: split,
      issue: expected == null || (total - expected).abs() > 1e-8
          ? 'Тавиурын нийлбэр агуулахын үлдэгдэлтэй зөрсөн'
          : null,
    );
  }
}

// The quick report endpoint accepts one complete balance per stock ID.
// Preserve the independent readings locally and in the CSV until every
// placement of a lot can be sent together and the server has accepted it.
class _CountLot {
  _CountLot(this.id, this.expected);
  final Object id;
  final num expected;
  final lines = <_StockLine>[];
}

class _CountReport {
  final rows = <_Row>[];
  final snapshot = <String, _CountEntry>{};
  final held = <_StockLine, String>{};
  int merged = 0;

  _CountReport(
    _CountInventory inventory,
    _CountBook book,
    Map<_StockLine, String> keys,
  ) {
    final visited = <_CountLot>{};
    for (final entry in book.entries.values) {
      final lot = inventory.lots[entry.line];
      if (lot == null || !visited.add(lot)) continue;
      final readings = [
        for (final line in lot.lines)
          if (book.entries[keys[line]] case final recorded?) recorded,
      ];
      final dates = readings.map((e) => e.expiry).toSet();
      final issue = readings.length != lot.lines.length
          ? 'Тавиур ${readings.length} / ${lot.lines.length} · Бусад тавиураа тоолно уу.'
          : dates.length != 1
          ? 'Нэг лотын дуусах огноо зөрж байна. Тавиур бүрийг шалгана уу.'
          : null;
      if (issue != null) {
        for (final item in readings) {
          held[item.line] = issue;
        }
        continue;
      }
      var total = 0;
      var latest = readings.first.at;
      for (final item in readings) {
        snapshot[keys[item.line]!] = item;
        total += item.value;
        if (item.at.isAfter(latest)) latest = item.at;
      }
      if (readings.length > 1) merged++;
      final loc = _countLocation(readings.first.line);
      rows.add({
        'stock_id': lot.id,
        if (readings.length == 1 && loc.isNotEmpty) 'location_id': loc,
        'expected': lot.expected,
        'counted': total,
        if (dates.single.isNotEmpty) 'expiration_date': dates.single,
        'at': latest.toUtc().toIso8601String(),
      });
    }
  }
}
