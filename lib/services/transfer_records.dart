part of '../main.dart';

class _TransferInvoice {
  _TransferInvoice(this.from, this.to, this.direction, this.orderId, this.date);
  final String? from, to, orderId;
  final String direction;
  String date;
  final warehouses = <String>{};
  bool checkedDetails = false;
  final reportLines = <_Row>[];
  final reportKeys = <String>{};
  bool get needsDetails =>
      canLoad &&
      !checkedDetails &&
      (_orderLines.isEmpty || reportLines.length > _orderLines.length);

  final numbers = <String>{};
  final receipts = <String>{};
  final receiptIds = <String>{};
  bool get canLoad =>
      (orderId != null && from != null) ||
      (to != null && receiptIds.length == 1);
  final _orderLines = <_Row>[];
  List<_Row>? _combined;
  List<_Row> get lines => _combined ??= _reconcile();

  List<_Row> _reconcile() {
    if (_orderLines.isEmpty) return reportLines;
    if (reportLines.isEmpty) return _orderLines;
    // Combine partial lists only if both expose the same line identifier.
    // Two equal product codes can represent two legitimate lots.
    final ids = <String, _Row>{};
    for (final line in [...reportLines, ..._orderLines]) {
      final key = _lineKey(line);
      if (key == null)
        return _orderLines.length >= reportLines.length
            ? _orderLines
            : reportLines;
      final before = ids[key];
      ids[key] = before == null
          ? line
          : {
              ...before,
              for (final e in line.entries)
                if (e.value != null && e.value != '') e.key: e.value,
            };
    }
    return ids.values.toList();
  }

  static String? _lineKey(_Row row) => _linkedId([
    row['order_item_id'],
    row['orderItemId'],
    row['order_detail_id'],
    row['line_id'],
  ]);
  final amounts = <num>{};
  String get title =>
      numbers.singleOrNull ??
      (numbers.isEmpty ? receipts.singleOrNull : null) ??
      _noInvoiceNumber;
  String get subtitle => _joinFields([
    direction,
    date,
    if (receipts.length == 1 && receipts.single != title)
      'Орлого № ${receipts.single}',
  ]);
  num? get amount =>
      amounts.singleOrNull ?? _completeSum(lines.map(_transferGross));
  String get search =>
      _joinFields([title, subtitle, ...numbers, ...receipts, ...warehouses])
          .toLowerCase();

  // A receiving document is a fallback for an unavailable order. Its stock
  // rows and the order's sale rows must never be counted twice.
  void useOrderLines(List<_Row> items) {
    if (items.isEmpty || items.length < _orderLines.length) return;
    _combined = null;
    _orderLines
      ..clear()
      ..addAll(items);
  }

  void addReportLine(_Row row) {
    _combined = null;
    final id = _lineKey(row);
    if (id != null && !reportKeys.add(id)) return;
    reportLines.add(row);
  }
}

num? _completeSum(Iterable<num?> values) {
  num total = 0;
  var any = false;
  for (final n in values) {
    if (n == null) return null;
    any = true;
    total += n;
  }
  return any ? total : null;
}

num? _transferGross(_Row r) =>
    _amount(r['gross_line_after'] ?? r['gross_line_total']);
String _transferLot(_Row r) =>
    _readDispatchNote(r['note']).fields.lot ?? _stockLot(r);

_Row? _transferProduct(_Row row) {
  final product = row['product'];
  final name = _linkedId([
    row['product_display_name'],
    row['product_name'],
    row['productName'],
    row['product_mn_name'],
    row['mn_name'],
    if (product is Map) product['name'],
    if (product is String) product,
    if (row['quantity'] != null || row['qty'] != null) row['name'],
  ]);
  final sku = _linkedId([
    row['sku'],
    row['product_code'],
    row['productCode'],
    if (product is Map) product['code'],
  ]);
  if (name == null &&
      sku == null &&
      row['product_id'] == null &&
      row['productId'] == null)
    return null;
  return {
    ...row,
    if (name != null) 'product_name': name,
    if (sku != null) 'sku': sku,
    'quantity': row['quantity'] ?? row['qty'],
    'gross_line_after':
        row['gross_line_after'] ??
        row['grossLineAfter'] ??
        row['gross_line_total'] ??
        row['grossLineTotal'],
    'barcode': row['barcode'] ?? row['barCode'],
    'color_name': row['color_name'] ?? row['colorName'],
    'size_name': row['size_name'] ?? row['sizeName'],
    'batch_number': row['batch_number'] ?? row['batchNumber'] ?? _stockLot(row),
  };
}

typedef _RoutePair = ({String from, String to, String? fromId, String? toId});

// A report may give exact IDs, names, or an ordered direction label.
// Reject any conflicting identifiers instead of trusting an unrelated buyer.
_RoutePair? _transferRoute(
  _Row row,
  Map<String, String> sites,
  List<_Row> refs, {
  bool orderHeader = false,
}) {
  final order = row['order'];
  final sources = [row, if (order is Map) order];
  Set<String> read(List<String> keys) => {
    for (final s in sources)
      for (final key in keys)
        if (_linkedId([s[key]]) case final id?) id,
  };
  final fromIds = read([
    'source_branch_id',
    'linked_source_id',
    'sender_branch_id',
    'sending_branch_id',
    'sourceBranchId',
    'from_branch_id',
    'fromBranchId',
    'branch_id',
    'branchId',
  ]);
  final toIds = read([
    'destination_branch_id',
    'linked_branch_id',
    'target_branch_id',
    'receiver_branch_id',
    'destinationBranchId',
    'to_branch_id',
    'toBranchId',
    'receiving_branch_id',
    'receivingBranchId',
  ]);
  final fromNames = read([
    'source_branch_name',
    'sender_branch_name',
    'sourceBranchName',
    'from_branch_name',
    'branch_name',
    'branchName',
  ]);
  final toNames = read([
    'destination_branch_name',
    'receiver_branch_name',
    'destinationBranchName',
    'to_branch_name',
    'receiving_branch_name',
    'receivingBranchName',
  ]);
  for (final s in sources) {
    for (final entry in [
      ('branch', fromIds, fromNames),
      ('source_branch', fromIds, fromNames),
      ('from_branch', fromIds, fromNames),
      ('receiving_branch', toIds, toNames),
      ('destination_branch', toIds, toNames),
      ('to_branch', toIds, toNames),
    ]) {
      final b = s[entry.$1];
      if (b is! Map) continue;
      if (_linkedId([b['id'], b['branch_id']]) case final id?) entry.$2.add(id);
      if (_linkedId([b['name'], b['branch_name']]) case final name?)
        entry.$3.add(name);
    }
  }
  if (fromIds.length > 1 ||
      toIds.length > 1 ||
      [...fromIds, ...toIds].any((id) => !sites.containsKey(id)))
    return null;
  final from = {
    for (final id in fromIds) sites[id]!,
    ...fromNames.map(_companyLabel).whereType<String>(),
  };
  final to = {
    for (final id in toIds) sites[id]!,
    ...toNames.map(_companyLabel).whereType<String>(),
  };
  if ((from.isEmpty && fromNames.isNotEmpty) ||
      (to.isEmpty && toNames.isNotEmpty))
    return null;
  final label =
      (row['direction_label'] ??
              row['directionLabel'] ??
              row['direction'] ??
              '')
          .toString();
  if (!orderHeader && !label.contains('↔')) {
    final names = label
        .split(RegExp(r'[^a-zA-Zа-яА-ЯёЁөүӨҮ0-9]+'))
        .map(
          (word) => _companyLabel(
            word.replaceFirst(
              RegExp(r'(ээс|аас|өөс|оос|рүү|руу)$', caseSensitive: false),
              '',
            ),
          ),
        )
        .whereType<String>()
        .toList();
    if (names.length == 2) {
      final reverse = label.contains('←') || label.contains('<-');
      from.add(reverse ? names.last : names.first);
      to.add(reverse ? names.first : names.last);
    }
  }
  if (to.isEmpty) {
    final buyer = _companyBranch({
      if (order is Map) ...Map<String, dynamic>.from(order),
      ...row,
    }, refs);
    if (buyer != null && sites.containsKey(buyer)) {
      toIds.add(buyer);
      to.add(sites[buyer]!);
    }
  }
  if (from.length != 1 || to.length != 1 || from.single == to.single)
    return null;
  String? resolve(Set<String> explicit, String site) =>
      explicit.singleOrNull ??
      sites.keys.where((key) => sites[key] == site).singleOrNull;
  return (
    from: from.single,
    to: to.single,
    fromId: resolve(fromIds, from.single),
    toId: resolve(toIds, to.single),
  );
}

// Legal suffixes and punctuation vary between the customer and branch
// directories. A substring match would also include unrelated clinics.
String _legalName(Object? s) {
  final key = (s ?? '')
      .toString()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-zа-яёөү0-9]+'), '')
      .replaceFirst(RegExp(r'(ххк|llc|ltd)$'), '');
  return _companyLabel(key) ?? key;
}

String? _companyBranch(_Row buyer, List<_Row> refs) {
  String? field(_Row row, String key) {
    final owner = row['company'];
    return _linkedId([
      row['company_$key'],
      if (key == 'id') row['companyId'],
      if (key == 'name') row['companyName'],
      if (key == 'register_number') row['companyRegisterNumber'],
      if (owner is Map) owner[key],
      if (key == 'name' && owner is String) owner,
    ]);
  }

  final id = field(buyer, 'id'), reg = field(buyer, 'register_number');
  final name = _legalName(field(buyer, 'name'));
  final matches = <String>{};
  for (final b in refs) {
    final targetId = field(b, 'id'), targetReg = field(b, 'register_number');
    if (id != null && targetId != null && id != targetId) continue;
    if (reg != null && targetReg != null && reg != targetReg) continue;
    if (id != null && id == targetId ||
        reg != null && reg == targetReg ||
        name.isNotEmpty &&
            [
              b['name'],
              b['branch_name'],
              field(b, 'name'),
            ].map(_legalName).contains(name)) {
      matches.add(b['id'].toString());
    }
  }
  return matches.singleOrNull;
}

String? _transferReceiptId(_Row r) => _linkedId([
  r['receiving_invoice_id'],
  r['incoming_invoice_id'],
  r['transfer_in_invoice_id'],
  r['receivingInvoiceId'],
  r['incomingInvoiceId'],
  r['transferInInvoiceId'],
  if (r['receiving_invoice'] is Map) r['receiving_invoice']['id'],
]);

Set<String> _sourceValues(Iterable<Object?> values) => {
  for (final value in values)
    if (_linkedId([value]) case final id?) id,
};

Set<String> _receiptOrders(_Row r) => _sourceValues([
  r['source_order_id'],
  r['out_order_id'],
  r['order_id'],
  r['sourceOrderId'],
  r['outOrderId'],
  r['orderId'],
  if (r['source_order'] is Map) r['source_order']['id'],
  if (r['order'] is Map) r['order']['id'],
]);

Set<String> _receiptBranches(_Row r) => _sourceValues([
  r['source_branch_id'],
  r['from_branch_id'],
  r['sourceBranchId'],
  r['fromBranchId'],
  for (final b in [r['source_order'], r['order']])
    if (b is Map) ...[
      b['branch_id'],
      b['branchId'],
      if (b['branch'] is Map) b['branch']['id'],
    ],
]);

String? _receiptSourceOrder(_Row r) => _receiptOrders(r).singleOrNull;
String? _receiptSourceBranch(_Row r) => _receiptBranches(r).singleOrNull;
bool _conflictingReceipt(_Row r) =>
    _receiptBranches(r).length > 1 || _receiptOrders(r).length > 1;
String _receivingNumber(_Row row) => _invoiceNumber(
  Map<String, dynamic>.from(row)
    ..remove('order')
    ..remove('out_invoice')
    ..remove('outInvoice')
    ..removeWhere(
      (key, _) =>
          key.startsWith('out_invoice_') || key.startsWith('outInvoice'),
    ),
  header: true,
);

String _orderState(_Row row) =>
    (row['status_code'] ??
            row['statusCode'] ??
            row['order_status_code'] ??
            row['status'] ??
            '')
        .toString()
        .trim()
        .toUpperCase()
        .replaceFirst(RegExp(r'^ORDER_STATUS_'), '');
bool _shipped(_Row row) => const {
  'SHIPPING',
  'DELIVERED',
  'DONE',
  'COMPLETED',
  'SHIPPED',
}.contains(_orderState(row));
bool _inactiveTransfer(_Row row) => const {
  'DRAFT',
  'CANCELLED',
  'CANCELED',
  'REJECTED',
  'VOID',
  'RETURNED',
}.contains(_orderState(row));

/// Reconcile only documents belonging to the two authorized companies.
/// An incoming header may point back to a shipment even when the shipment
/// doesn't carry the receiving branch or receipt ID.
class _TransferSources {
  _TransferSources(this.sites, this.refs);
  final Map<String, String> sites;
  final List<_Row> refs;
  final receipts = <String, List<_Row>>{};
  final matchedReceipts = <(String, String)>{};
  final targets = <(String, String), String>{};
  final byOrder = <String, List<_Row>>{};
  final orders = <String, List<_Row>>{};
  final byNumber = <(String, String, String), List<_Row>>{};

  void collect(List<_Row> outgoing, List<_Row> incoming) {
    for (final r in incoming) {
      if (_inactiveTransfer(r) || _conflictingReceipt(r)) continue;
      final id = _documentId(r);
      if (id.isEmpty) continue;
      (receipts[id] ??= []).add(r);
      final source = _receiptSourceOrder(r);
      if (source != null) (byOrder[source] ??= []).add(r);
    }
    for (final o in outgoing) {
      final id = _documentId(o, outgoing: true);
      if (id.isNotEmpty) (orders[id] ??= []).add(o);
    }
  }

  _Row? linkedOrder(_Row order) {
    final id = _documentId(order, outgoing: true);
    if (_inactiveTransfer(order)) return null;
    final source = order['branch_id'].toString();
    final receiptId = _transferReceiptId(order);
    final related = receiptId == null ? byOrder[id] : receipts[receiptId];
    final linked = related?.where((r) {
      final branch = _receiptSourceBranch(r);
      final origin = _receiptSourceOrder(r);
      return r['branch_id'] != source &&
          (branch == null || branch == source) &&
          (origin == null || origin == id) &&
          (branch != null || receiptId != null || orders[id]?.length == 1);
    }).singleOrNull;
    if (!_shipped(order) && linked == null) return null;
    if (linked == null && related != null && receiptId != null) return null;
    final row = {
      ...order,
      if (linked != null) ...{
        'receiving_invoice_id': _documentId(linked),
        if (_receivingNumber(linked).isNotEmpty)
          'receiving_invoice_number': _receivingNumber(linked),
        'linked_branch_id': linked['branch_id'],
      },
    };
    final route = _transferRoute(row, sites, refs, orderHeader: true);
    if (route == null) return null;
    if (linked != null)
      matchedReceipts.add(('${linked['branch_id']}', _documentId(linked)));
    if (route.toId != null && id.isNotEmpty)
      targets[(source, id)] = route.toId!;
    final number = _invoiceNumber(row, header: true);
    if (number.isNotEmpty && id.isNotEmpty) {
      (byNumber[(route.from, route.to, number)] ??= []).add(row);
    }
    return row;
  }

  _Row? receiptOnly(_Row receipt) {
    final id = _receiptSourceOrder(receipt),
        source = _receiptSourceBranch(receipt);
    if (source == null ||
        matchedReceipts.contains((
          '${receipt['branch_id']}',
          _documentId(receipt),
        )) ||
        _conflictingReceipt(receipt) ||
        _inactiveTransfer(receipt) ||
        id != null && orders.containsKey(id) ||
        _documentId(receipt).isEmpty)
      return null;
    return {
      'source_branch_id': source,
      'receiving_branch_id': receipt['branch_id'],
      if (id != null) 'order_id': id,
      'receiving_invoice_id': _documentId(receipt),
      'receiving_invoice_number': _receivingNumber(receipt),
      'invoice_date': _invoiceDate(receipt),
    };
  }

  // The line report sometimes omits the order ID. A printed invoice number
  // alone cannot uniquely identify a transfer across branches or dates.
  _Row? report(_Row row) {
    if (_inactiveTransfer(row)) return null;
    final id = _linkedId([
      row['order_id'],
      row['orderId'],
      row['out_invoice_id'],
      row['outInvoiceId'],
      if (row['order'] is Map) row['order']['id'],
    ]);
    final route = _transferRoute(row, sites, refs);
    _Row? header;
    if (id != null) {
      final candidate = orders[id]
          ?.where(
            (o) => route?.fromId == null || o['branch_id'] == route?.fromId,
          )
          .singleOrNull;
      if (candidate != null) {
        if (_inactiveTransfer(candidate)) return null;
        header = candidate;
      }
    } else if (route != null) {
      final number = _invoiceNumber(row, header: true);
      final date = _invoiceDate(row);
      final warehouse = _transferWarehouse(row);
      header = byNumber[(route.from, route.to, number)]?.where((o) {
        final other = _transferWarehouse(o);
        return (route.fromId == null || route.fromId == o['branch_id']) &&
            (date.isEmpty ||
                _invoiceDate(o).isEmpty ||
                _invoiceDate(o) == date) &&
            (warehouse == null || other == null || warehouse == other);
      }).singleOrNull;
    }
    if (header == null) return row;
    final link =
        targets[(
          '${header['branch_id']}',
          _documentId(header, outgoing: true),
        )];
    return {
      ...row,
      'order_id': _documentId(header, outgoing: true),
      'linked_source_id': header['branch_id'],
      if (link != null) 'linked_branch_id': link,
      if (_invoiceNumber(row, header: true).isEmpty)
        'invoice_number': _invoiceNumber(header, header: true),
    };
  }
}

String? _transferWarehouse(_Row r) => _linkedId([
  r['warehouse_name'],
  r['warehouseName'],
  r['warehouse_id'],
  r['warehouseId'],
]);
