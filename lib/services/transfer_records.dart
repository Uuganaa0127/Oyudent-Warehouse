part of '../main.dart';

class _TransferInvoice {
  _TransferInvoice(this.from, this.to, this.direction, this.orderId, this.date);
  final String? from, to, orderId;
  final String direction;
  String date;
  String? orderNumber;
  final warehouses = <String>{};
  bool checkedDetails = false, partial = false;
  final receiptPreviews = <String, List<_Row>>{};
  final reportLines = <_Row>[];
  final reportKeys = <String>{};
  // Order list items can be a preview, even if they outnumber the report.
  bool get needsDetails => canLoad && !checkedDetails;

  final numbers = <String>{};
  final receipts = <String>{};
  final receiptIds = <String>{};
  bool get canLoad =>
      (orderId != null && from != null) ||
      (to != null && receiptIds.isNotEmpty);
  List<_Row> _orderLines = [];
  List<_Row> _receiptLines = [];
  List<_Row>? _combined;
  List<_Row> get lines => _combined ??= _mergeLines(
    _mergeLines(_orderLines, reportLines),
    _receiptLines,
    receiving: true,
  );

  // Stock and receipt IDs live in different namespaces from order lines.
  static String? _lineKey(_Row row) => _linkedId([
    row['order_item_id'],
    row['orderItemId'],
    row['source_order_item_id'],
    row['sourceOrderItemId'],
    row['order_detail_id'],
    row['orderDetailId'],
    row['line_id'],
    row['lineId'],
  ]);

  static _Row _prefer(_Row primary, _Row other) => {
    ...other,
    for (final e in primary.entries)
      if (e.value != null && e.value != '') e.key: e.value,
  };

  // Each source is a partial view of the same invoice. Reserve explicit
  // matches first, then consume compatible occurrences one-for-one. Never
  // merge two different order item IDs, even for the same product and lot.
  static List<_Row> _mergeLines(
    List<_Row> primary,
    List<_Row> other, {
    bool receiving = false,
  }) {
    if (primary.isEmpty) return other;
    if (other.isEmpty) return primary;
    final result = [...primary];
    final byId = <String, int>{
      for (var i = 0; i < primary.length; i++)
        if (_lineKey(primary[i]) case final id?) id: i,
    };
    final available = {for (var i = 0; i < primary.length; i++) i};
    final unmatched = <_Row>[];
    for (final row in other) {
      final index = byId[_lineKey(row)];
      if (index == null) {
        unmatched.add(row);
      } else {
        result[index] = _prefer(result[index], row);
        available.remove(index);
      }
    }
    // A lot-specific row should match its lot before an unspecified row can
    // consume that slot. Preserve the original order for any extra products.
    final pending = List.generate(unmatched.length, (i) => i)
      ..sort(
        (i, j) =>
            _specificity(unmatched[j]).compareTo(_specificity(unmatched[i])),
      );
    final matched = <int>{};
    final remaining = <int, num>{};
    for (final j in pending) {
      if (available.isEmpty && remaining.isEmpty) break;
      final row = unmatched[j];
      int? best;
      var score = 0;
      for (final i in available) {
        final candidate = _matchScore(primary[i], row);
        if (candidate > score) {
          score = candidate;
          best = i;
        }
      }
      // Several partial receipts can fulfil a single order line. Prefer an
      // unused order occurrence before allocating any remaining units.
      final received = receiving ? _amount(row['quantity']) : null;
      if (best == null && received != null && received > 0) {
        for (final slot in remaining.entries) {
          if (slot.value < received) continue;
          final candidate = _matchScore(primary[slot.key], row);
          if (candidate > score) {
            score = candidate;
            best = slot.key;
          }
        }
      }
      if (best == null) continue;
      final first = available.remove(best);
      if (received != null && received > 0) {
        final units =
            remaining.remove(best) ?? _amount(primary[best]['quantity']);
        if (units != null && units > received)
          remaining[best] = units - received;
      }
      // A single receipt's lot or price need not apply to a split order.
      result[best] = first ? _prefer(primary[best], row) : primary[best];
      matched.add(j);
    }
    for (var j = 0; j < unmatched.length; j++) {
      if (!matched.contains(j)) result.add(unmatched[j]);
    }
    return result;
  }

  static int _specificity(_Row row) =>
      (_transferLot(row).isNotEmpty ? 4 : 0) +
      (row['variant_id'] != null ? 2 : 0) +
      (_lineKey(row) != null ? 1 : 0);

  static int _matchScore(_Row a, _Row b) {
    if (_lineKey(a) != null && _lineKey(b) != null) return 0;
    bool shared(String key) => a[key] != null && b[key] != null;
    bool same(String key) => shared(key) && a[key] == b[key];
    for (final key in const ['product_id', 'variant_id']) {
      if (shared(key) && !same(key)) return 0;
    }
    if (!same('variant_id')) {
      for (final key in const [
        'size_name',
        'color_name',
        'unit_name',
        'variant_code',
        'barcode',
      ]) {
        if (shared(key) && !same(key)) return 0;
      }
    }
    final byName =
        shared('product_name') &&
        a['product_name'].toString().toLowerCase() ==
            b['product_name'].toString().toLowerCase();
    if (!same('product_id') &&
        !same('variant_id') &&
        !same('barcode') &&
        !same('sku') &&
        !byName)
      return 0;
    if (!same('variant_id') &&
        !same('barcode') &&
        shared('sku') &&
        !same('sku'))
      return 0;
    final lotA = _transferLot(a), lotB = _transferLot(b);
    final hasLots = lotA.isNotEmpty && lotB.isNotEmpty;
    if (hasLots && lotA != lotB) return 0;
    return 1 +
        (hasLots ? 32 : 0) +
        (same('variant_id') ? 16 : 0) +
        (same('product_id') ? 8 : 0) +
        (same('barcode') ? 4 : 0) +
        (same('sku') ? 2 : 0) +
        (same('quantity') ? 1 : 0);
  }

  final amounts = <num>{};
  String get title =>
      orderNumber ??
      numbers.singleOrNull ??
      (numbers.isEmpty ? receipts.singleOrNull : null) ??
      _noInvoiceNumber;
  String get subtitle => _joinFields([
    direction,
    date,
    for (final number in receipts)
      if (number != title) 'Орлого № $number',
  ]);
  num? get amount =>
      amounts.singleOrNull ?? _completeSum(lines.map(_transferGross));
  String get search =>
      _joinFields([title, subtitle, ...numbers, ...receipts, ...warehouses])
          .toLowerCase();

  void useOrderLines(List<_Row> items) {
    if (items.isEmpty) return;
    final seen = <String>{};
    final incoming = items.where((row) {
      final id = _lineKey(row);
      return id == null || seen.add(id);
    }).toList();
    _orderLines = _mergeLines(incoming, _orderLines);
    _combined = null;
  }

  void useReceiptLines(List<_Row> items) {
    // Receive all linked documents together. Two receipts may legitimately
    // contain the same variant. Use received units, not the current balance.
    _receiptLines = [
      for (final row in items)
        {
          // Generic line IDs here are receipt-local, not order item IDs.
          for (final e in row.entries)
            if (e.key != 'line_id' && e.key != 'lineId') e.key: e.value,
          'quantity':
              _amount(row['first_quantity'] ?? row['firstQuantity']) ??
              _amount(row['received_quantity'] ?? row['receivedQuantity']) ??
              row['quantity'],
        },
    ];
    _combined = null;
  }

  void addReportLine(_Row row) {
    final id = _lineKey(row);
    final key = id == null ? jsonEncode(row) : 'item:$id';
    if (!reportKeys.add(key)) return;
    _combined = null;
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
  Map fields(Object? value) => value is Map ? value : const {};
  final variant = fields(
    row['variant'] ?? row['product_variant'] ?? row['productVariant'],
  );
  final product = fields(row['product'] ?? variant['product']);
  String? field(List<String> keys) => _linkedId([
    for (final source in [row, variant, product])
      for (final key in keys) source[key],
  ]);
  String? attribute(String key) {
    final label = '${key}Name';
    for (final source in [row, variant, product]) {
      final value = source[key];
      final name = _linkedId([
        source['${key}_name'],
        source[label],
        fields(value)['name'],
        value,
      ]);
      if (name != null) return name;
    }
    return null;
  }

  final productId = _linkedId([
    field(['product_id', 'productId']),
    product['id'],
  ]);
  final variantId = _linkedId([
    field([
      'variant_id',
      'variantId',
      'product_variant_id',
      'productVariantId',
    ]),
    variant['id'],
  ]);
  final quantity = [
    row['quantity'],
    row['qty'],
    row['order_quantity'],
    row['orderQuantity'],
    row['first_quantity'],
    row['firstQuantity'],
    row['received_quantity'],
    row['receivedQuantity'],
  ].map(_amount).nonNulls.firstOrNull;
  final name = _linkedId([
    field([
      'product_display_name',
      'productDisplayName',
      'product_name',
      'productName',
      'product_mn_name',
      'productMnName',
    ]),
    product['display_name'],
    product['displayName'],
    product['name'],
    product['mn_name'],
    product['mnName'],
    row['mn_name'],
    row['mnName'],
    row['product'],
    variant['product'],
    if (quantity != null) row['name'],
  ]);
  final sku = _linkedId([
    field(['sku', 'variant_sku', 'product_code', 'productCode']),
    product['code'],
  ]);
  final barcode = field(['barcode', 'barCode']);
  if (name == null &&
      sku == null &&
      productId == null &&
      variantId == null &&
      barcode == null)
    return null;
  return {
    ...row,
    if (name != null) 'product_name': name,
    if (row.containsKey('product_display_name')) 'product_display_name': name,
    if (productId != null) 'product_id': productId,
    if (variantId != null) 'variant_id': variantId,
    if (sku != null) 'sku': sku,
    'quantity': quantity,
    'gross_line_after':
        row['gross_line_after'] ??
        row['grossLineAfter'] ??
        row['gross_line_total'] ??
        row['grossLineTotal'],
    'barcode': barcode,
    'variant_code': _linkedId([
      field(['variant_code', 'variantCode']),
      variant['code'],
    ]),
    'variant_name': _linkedId([
      field(['variant_name', 'variantName']),
      variant['name'],
    ]),
    'ref_number': field(['ref_number', 'refNumber', 'reference', 'ref']),
    'color_name': attribute('color'),
    'size_name': attribute('size'),
    'unit_name':
        attribute('unit') ?? field(['unit_of_measure', 'unitOfMeasure']),
    'batch_number': _linkedId([
      _stockLot(row),
      row['batchNumber'],
      row['lotNumber'],
      row['lotNo'],
    ]),
  };
}

typedef _RoutePair = ({String from, String to, String? fromId, String? toId});

// A report may give exact IDs, names, or an ordered direction label.
// Reject any conflicting identifiers instead of trusting an unrelated buyer.
_RoutePair? _transferRoute(
  _Row row,
  Map<String, String> sites,
  List<_Row> refs,
) {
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
      if (b is String && b.trim().isNotEmpty) {
        if (sites.containsKey(b)) {
          entry.$2.add(b);
        } else {
          entry.$3.add(b);
        }
      }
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
  if (!label.contains('↔')) {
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
String _legalName(Object? value) {
  final key = (value ?? '')
      .toString()
      .toLowerCase()
      .replaceAll(RegExp(r'''[\s\-.,'"“”()]+'''), '')
      .replaceFirst(RegExp(r'(ххк|llc|ltd)$'), '');
  if (!RegExp(r'^[a-zа-яёөү0-9]+$').hasMatch(key)) return key;
  return _companyLabel(key) ?? key;
}

typedef _TransferBuyer = ({String name, String? id, String? reg});

// Never use the order or branch's own ID as a customer ID.
_TransferBuyer? _buyerFields(_Row row, {bool directory = false}) {
  final company = row['company'];
  final ids = _sourceValues([
    if (directory) row['id'],
    row['company_id'],
    row['companyId'],
    if (company is Map) company['id'],
  ]);
  final regs = _sourceValues([
    if (directory) ...[row['register_number'], row['registerNumber']],
    row['company_register_number'],
    row['companyRegisterNumber'],
    if (company is Map) ...[
      company['register_number'],
      company['registerNumber'],
    ],
  ]).map((s) => s.toUpperCase()).toSet();
  final names = _sourceValues([
    if (directory)
      row['name'] ?? row['mn_name'] ?? row['mnName'] ?? row['title'],
    row['company_name'],
    row['companyName'],
    if (company is Map) company['name'],
    if (company is String) company,
  ]).map(_legalName).where((s) => s.isNotEmpty).toSet();
  if (ids.length > 1 || regs.length > 1 || names.length > 1) return null;
  return (
    name: names.singleOrNull ?? '',
    id: ids.singleOrNull,
    reg: regs.singleOrNull,
  );
}

// A branch's parent company may own both sites. POS selects a billing
// customer from /company/ref independently of the source branch.
List<_Row> _withTransferBuyers(List<_Row> refs, List<_Row> companies) {
  final customers = companies
      .map((r) => _buyerFields(r, directory: true))
      .whereType<_TransferBuyer>()
      .toSet();
  final owners = refs
      .map((r) => _buyerFields(r))
      .whereType<_TransferBuyer>()
      .toList();
  final knownIds = {...customers.map((c) => c.id), ...owners.map((c) => c.id)};
  final knownRegs = {
    ...customers.map((c) => c.reg),
    ...owners.map((c) => c.reg),
  };

  _TransferBuyer? resolve(_Row branch) {
    final site = _siteName(branch);
    final name = _legalName(branch['name'] ?? branch['branch_name']);
    if (site == null || (name != site && name != _legalName(branch['id'])))
      return null;
    final candidates = customers.where((c) => c.name == site).toList();
    if (candidates.length > 1) return null;
    final customer = candidates.singleOrNull;
    final owner = _buyerFields(branch);
    String? id = customer?.id, reg = customer?.reg;
    if (owner != null &&
        (owner.name.isEmpty || owner.name == site) &&
        (customer == null ||
            id != null && id == owner.id ||
            reg != null && reg == owner.reg)) {
      if (owners.where((o) => o.id == owner.id).length == 1) id ??= owner.id;
      if (owners.where((o) => o.reg == owner.reg).length == 1)
        reg ??= owner.reg;
    }
    if (customers.any(
      (c) =>
          c.name.isNotEmpty &&
          c.name != site &&
          (id != null && c.id == id || reg != null && c.reg == reg),
    ))
      return null;
    return (name: site, id: id, reg: reg);
  }

  return [
    for (final b in refs)
      {
        ...b,
        '_transferBuyer': resolve(b),
        '_buyerIds': knownIds,
        '_buyerRegs': knownRegs,
      },
  ];
}

String? _companyBranch(_Row buyer, List<_Row> refs) {
  final customer = _buyerFields(buyer);
  if (customer == null ||
      customer.name.isNotEmpty && !_sites.contains(customer.name))
    return null;
  final branches = refs.every((b) => b.containsKey('_transferBuyer'))
      ? refs
      : _withTransferBuyers(refs, const []);
  final matches = <String>{};
  for (final b in branches) {
    final target = b['_transferBuyer'];
    if (target is! _TransferBuyer) continue;
    if (customer.name.isNotEmpty && customer.name != target.name) continue;
    if (customer.id != null &&
        customer.id != target.id &&
        (target.id != null || (b['_buyerIds'] as Set).contains(customer.id)))
      continue;
    if (customer.reg != null &&
        customer.reg != target.reg &&
        (target.reg != null || (b['_buyerRegs'] as Set).contains(customer.reg)))
      continue;
    if (customer.name == target.name ||
        customer.id != null && customer.id == target.id ||
        customer.reg != null && customer.reg == target.reg) {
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
  for (final key in [
    'receiving_invoice',
    'incoming_invoice',
    'receivingInvoice',
    'incomingInvoice',
  ])
    if (r[key] is Map) r[key]['id'],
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
  r['out_invoice_id'],
  r['outInvoiceId'],
  for (final key in [
    'source_order',
    'sourceOrder',
    'order',
    'out_invoice',
    'outInvoice',
  ])
    if (r[key] is Map) r[key]['id'],
]);

Set<String> _receiptBranches(_Row r) => _sourceValues([
  r['source_branch_id'],
  r['from_branch_id'],
  r['sourceBranchId'],
  r['fromBranchId'],
  r['sender_branch_id'],
  r['sending_branch_id'],
  for (final key in [
    'source_branch',
    'from_branch',
    'sourceBranch',
    'fromBranch',
  ])
    if (r[key] is Map) r[key]['id'],
  for (final b in [
    r['source_order'],
    r['order'],
    r['sourceOrder'],
    r['out_invoice'],
    r['outInvoice'],
  ])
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
// The linked order identifies the sender, not the owner of the receipt.
_Row _receiptOwner(_Row row) => _receiptSourceOrder(row) == null
    ? row
    : (Map<String, dynamic>.from(row)
        ..remove('order')
        ..remove('out_invoice')
        ..remove('outInvoice'));

String _outgoingNumber(_Row row) {
  final printed = _invoiceNumber({
    'out_invoice_number': row['out_invoice_number'],
    'outInvoiceNumber': row['outInvoiceNumber'],
    'out_invoice_no': row['out_invoice_no'],
    'outInvoiceNo': row['outInvoiceNo'],
    'out_invoice_num': row['order_invoice_number'],
    'outInvoiceNum': row['orderInvoiceNumber'],
  });
  if (printed.isNotEmpty) return printed;
  return _invoiceNumber(
    Map<String, dynamic>.from(row)..removeWhere(
      (key, _) => key.startsWith('in_invoice') || key.startsWith('inInvoice'),
    ),
    header: true,
  );
}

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
  'FAILED_DELIVERY',
}.contains(_orderState(row));

String? _receiptSenderByName(_Row row, Map<String, String> sites) {
  final names = _sourceValues([
    row['source_branch_name'],
    row['from_branch_name'],
    row['sender_branch_name'],
    row['sourceBranchName'],
    row['fromBranchName'],
    for (final key in [
      'source_branch',
      'from_branch',
      'sourceBranch',
      'fromBranch',
    ])
      if (row[key] is Map) row[key]['name'] else row[key],
    for (final key in ['order', 'source_order', 'sourceOrder'])
      if (row[key] is Map) row[key]['branch_name'],
  ]).map(_legalName).toSet();
  if (names.length != 1) return null;
  return sites.keys.where((key) => sites[key] == names.single).singleOrNull;
}

/// Reconcile only documents belonging to the two authorized companies.
/// An incoming header may point back to a shipment even when the shipment
/// doesn't carry the receiving branch or receipt ID.
class _TransferSources {
  _TransferSources(this.sites, this.refs);
  final Map<String, String> sites;
  final List<_Row> refs;
  final receipts = <String, List<_Row>>{};
  final linkedReceipts = <(String, String), List<_Row>>{};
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
    final direct = receiptId == null ? null : receipts[receiptId];
    bool compatible(_Row r) {
      final branch = _receiptSourceBranch(r);
      final origin = _receiptSourceOrder(r);
      return r['branch_id'] != source &&
          (branch == null || branch == source) &&
          (origin == null || origin == id) &&
          (branch != null ||
              _documentId(r) == receiptId ||
              orders[id]?.length == 1);
    }

    if (direct != null && !direct.any(compatible)) return null;
    final linked = {
      for (final r in [...?direct, ...?byOrder[id]])
        if (compatible(r)) (r['branch_id'].toString(), _documentId(r)): r,
    };
    final destinations = linked.keys.map((key) => key.$1).toSet();
    if (destinations.length > 1) return null;
    if (!_shipped(order) &&
        linked.isEmpty &&
        !(_orderState(order).isEmpty &&
            (receiptId != null ||
                order['shipped_at'] != null ||
                order['delivered_at'] != null)))
      return null;
    final row = {
      ...order,
      if (destinations.isNotEmpty) 'linked_branch_id': destinations.single,
    };
    final route = _transferRoute(row, sites, refs);
    if (route == null) return null;
    matchedReceipts.addAll(linked.keys);
    if (id.isNotEmpty && linked.isNotEmpty) {
      linkedReceipts[(source, id)] = linked.values.toList();
    }
    if (route.toId != null && id.isNotEmpty)
      targets[(source, id)] = route.toId!;
    final number = _outgoingNumber(row);
    if (number.isNotEmpty && id.isNotEmpty) {
      (byNumber[(route.from, route.to, number)] ??= []).add(row);
    }
    return row;
  }

  _Row? receiptOnly(_Row receipt) {
    final id = _receiptSourceOrder(receipt);
    final source =
        _receiptSourceBranch(receipt) ?? _receiptSenderByName(receipt, sites);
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
      final number = _outgoingNumber(row);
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
      if (_outgoingNumber(row).isEmpty)
        'invoice_number': _outgoingNumber(header),
    };
  }
}

String? _transferWarehouse(_Row r) => _linkedId([
  r['warehouse_name'],
  r['warehouseName'],
  r['warehouse_id'],
  r['warehouseId'],
]);
