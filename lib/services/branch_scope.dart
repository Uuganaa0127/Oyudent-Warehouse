part of '../main.dart';

// A buyer or supplier is not the branch that owns the document. Only use
// explicit branch information, including the branch on an embedded receipt.
bool _matchesBranch(
  Map row,
  String branch, {
  bool allowUnscoped = false,
  Iterable<_Row> refs = const [],
}) {
  if (branch.trim().isEmpty) return false;
  final ids = <String>{}, names = <String>{};
  void add(Set<String> target, Object? value) {
    if (value is! num && value is! String) return;
    final text = value.toString().trim();
    if (text.isNotEmpty && text != 'null') target.add(text);
  }

  for (final source in [
    row,
    for (final key in [
      'in_invoice',
      'inInvoice',
      'invoice',
      'order',
      'out_invoice',
      'outInvoice',
      'warehouse',
    ])
      if (row[key] is Map) row[key] as Map,
  ]) {
    add(ids, source['branch_id']);
    add(ids, source['branchId']);
    add(ids, source['branchID']);
    add(names, source['branch_name']);
    add(names, source['branchName']);
    final nested = source['branch'];
    if (nested is Map) {
      add(ids, nested['id']);
      add(ids, nested['branch_id']);
      add(ids, nested['branchId']);
      add(ids, nested['branchID']);
      add(names, nested['name']);
      add(names, nested['branch_name']);
      add(names, nested['branchName']);
    } else {
      add(names, nested);
    }
  }
  if (ids.any((id) => id != branch)) return false;
  if (names.isEmpty) return ids.isNotEmpty || allowUnscoped;
  for (final name in names) {
    if (name == branch) continue;
    final found = refs
        .where(
          (b) => [b['id'], b['name'], b['branch_name'], b['code']].any(
            (s) => s?.toString().trim().toLowerCase() == name.toLowerCase(),
          ),
        )
        .toList();
    if (found.length == 1 && found.single['id'].toString() == branch) continue;
    if (found.isNotEmpty) return false;
    final site = _companyLabel(name);
    final sites = refs
        .where((b) => site != null && _siteName(b) == site)
        .toList();
    if (sites.length == 1 && sites.single['id'].toString() == branch) continue;
    if (sites.isNotEmpty || ids.isEmpty || (site != null && refs.isNotEmpty))
      return false;
  }
  return true;
}

String _documentId(Map row, {bool outgoing = false}) =>
    _linkedId([
      row['id'],
      if (outgoing) ...[
        row['order_id'],
        row['orderId'],
        row['out_invoice_id'],
        row['outInvoiceId'],
        if (row['order'] is Map) row['order']['id'],
      ] else
        _orderInvoiceId(row),
    ]) ??
    '';

Future<List<_Row>> _branchDocuments(
  OyudentApi api,
  String branch,
  List<_Row> refs, {
  bool outgoing = false,
  bool fillMissing = true,
  bool comparison = false,
  VoidCallback? onPartial,
  _Row? response,
}) async {
  if (branch.isEmpty) throw const FormatException('Салбар сонгоно уу.');
  final route = outgoing ? '/order/list' : '/in-invoice/list';
  final body =
      response ??
      await api.get(
        '$route?no_paginate=1&sort=-created_at,-id&branch_id=${Uri.encodeQueryComponent(branch)}',
        allowPartial: onPartial != null,
      );
  if (body['partial'] == true || body['data'] is! List) onPartial?.call();
  if (!_matchesBranch(body, branch, refs: refs, allowUnscoped: true)) {
    onPartial?.call();
    return [];
  }
  final scoped = _atBranch(body, branch, refs: refs);
  final documents = <_Row>[];
  for (final doc in _asMapList(body)) {
    // On incoming transfer receipts the embedded order belongs to the
    // sending branch. Check receipt ownership independently of that order.
    if (!outgoing && _conflictingReceipt(doc)) continue;
    final owner = !outgoing ? _receiptOwner(doc) : doc;
    final explicit = comparison
        ? _linkedId(
            outgoing
                ? [
                    doc['source_branch_id'],
                    doc['from_branch_id'],
                    doc['sourceBranchId'],
                  ]
                : [
                    doc['receiving_branch_id'],
                    doc['destination_branch_id'],
                    doc['receivingBranchId'],
                  ],
          )
        : null;
    if (explicit != null && explicit != branch) continue;
    if (!_matchesBranch(
      owner,
      branch,
      refs: refs,
      allowUnscoped: scoped || explicit == branch,
    )) {
      if (!scoped &&
          explicit == null &&
          _matchesBranch(owner, branch, refs: refs, allowUnscoped: true)) {
        // An unmarked row from a mixed list cannot inherit the query branch.
        onPartial?.call();
      }
      continue;
    }
    final id = _documentId(doc, outgoing: outgoing);
    final number = outgoing ? _outgoingNumber(doc) : _receivingNumber(doc);
    documents.add({
      ...doc,
      'branch_id': branch,
      if (id.isNotEmpty) 'id': id,
      if (number.isNotEmpty) 'invoice_number': number,
    });
  }
  if (outgoing ||
      !fillMissing ||
      !documents.any(
        (doc) => _invoiceNumber(doc).isEmpty && _documentId(doc).isNotEmpty,
      ))
    return documents;

  // Some versions omit the printed number on receipt summaries but return
  // it on each stock detail. Fetch once, never one request for every invoice.
  final index = _ReceiptIndex();
  for (final doc in documents) {
    index.header(doc);
  }
  await index.details(api, branch, refs);
  return [
    for (final doc in documents)
      if (_invoiceNumber(doc).isEmpty && index.number(_documentId(doc)) != null)
        {...doc, 'invoice_number': index.number(_documentId(doc))}
      else
        doc,
  ];
}

// Local to one branch request. IDs are for joining only, never displayed
// in place of a missing supplier invoice number.
class _ReceiptIndex {
  final _numbers = <String, Set<String>>{};
  final _byStock = <String, List<_Row>>{};

  void header(_Row doc) {
    final id = _documentId(doc);
    if (id.isEmpty) return;
    final number = _invoiceNumber(doc);
    final values = _numbers[id] ??= {};
    if (number.isNotEmpty) values.add(number);
  }

  String? number(String? id) => _numbers[id]?.singleOrNull;

  void stock(_Row row) {
    if (_stockRowId(row) case final sid?) (_byStock[sid] ??= []).add(row);
  }

  Future<void> details(OyudentApi api, String branch, List<_Row> refs) async {
    try {
      final result = await api.get(
        '/in-invoice/stock-detail/list?no_paginate=1&branch_id=${Uri.encodeQueryComponent(branch)}',
      );
      if (!_matchesBranch(result, branch, refs: refs, allowUnscoped: true))
        return;
      final scoped = _atBranch(result, branch, refs: refs);
      for (final detail in _asMapList(result)) {
        final id = _orderInvoiceId(detail);
        if (!_matchesBranch(
          detail,
          branch,
          refs: refs,
          allowUnscoped: scoped || _numbers.containsKey(id),
        ))
          continue;
        if (id != null && id.isNotEmpty) {
          if (!_lineBelongsToInvoice(
            detail,
            branch,
            id,
            refs: refs,
            outgoing: false,
          ))
            continue;
          final value = _invoiceNumber(detail);
          if (value.isNotEmpty) (_numbers[id] ??= {}).add(value);
        }
        stock(detail);
      }
    } on Exception {
      // A missing permission on receipt details must not prevent counting.
    }
  }

  _Row enrich(_Row row) {
    final receipt = _orderInvoiceId(row);
    if (_invoiceNumber(row).isEmpty && number(receipt) != null) {
      row = {...row, 'invoice_number': number(receipt)};
    }
    final stockId = _stockRowId(row);
    if (stockId == null) return row;
    final matches = _byStock[stockId]
        ?.where((r) => _sameStockFields(row, r))
        .toList();
    if (matches == null || matches.isEmpty) return row;
    final ids = matches
        .map(_orderInvoiceId)
        .whereType<String>()
        .where((v) => v.isNotEmpty)
        .toSet();
    if (ids.length > 1) return row;
    // Reuse verified detail costs here so the dashboard doesn't need to
    // fetch this same branch's details a second time for valuation.
    final cost = matches
        .map((r) => _amount(r['unit_cost']))
        .toSet()
        .singleOrNull;
    final id = ids.singleOrNull;
    final printed = {
      ...?_numbers[id ?? receipt],
      for (final r in matches)
        if (_invoiceNumber(r).isNotEmpty) _invoiceNumber(r),
    }.singleOrNull;
    final existing = _invoiceNumber(row);
    if (existing.isNotEmpty && printed != null && existing != printed)
      return row;
    final expiry = matches
        .map(_lotExpiry)
        .where((date) => date.isNotEmpty)
        .toSet()
        .singleOrNull;
    return {
      ...row,
      if (_lotExpiry(row).isEmpty && expiry != null) 'expiration_date': expiry,
      if ((receipt ?? '').isEmpty && id != null) 'in_invoice_id': id,
      if (existing.isEmpty && printed != null) 'invoice_number': printed,
      if ((_amount(row['unit_cost']) ?? 0) <= 0 && cost != null && cost > 0)
        'unit_cost': cost,
    };
  }
}

Future<List<_Row>> _withReceiptNumbers(
  OyudentApi api,
  String branch,
  List<_Row> refs,
  List<_Row> rows,
) async {
  final missing = rows.where(
    (row) =>
        _invoiceNumber(row).isEmpty &&
        ((_orderInvoiceId(row) ?? '').isNotEmpty || _stockRowId(row) != null),
  );
  final missingDates = rows.any(
    (row) =>
        _stockRowId(row) != null &&
        _countVariantId(row).isNotEmpty &&
        _lotExpiry(row).isEmpty,
  );
  if (missing.isEmpty && !missingDates) return rows;
  final index = _ReceiptIndex();
  if (missing.isNotEmpty) {
    try {
      for (final doc in await _branchDocuments(
        api,
        branch,
        refs,
        fillMissing: false,
      )) {
        index.header(doc);
      }
    } on Exception {
      // Stock details can carry numbers even without access to the header list.
    }
  }
  if (missingDates ||
      missing.any((r) => index.number(_orderInvoiceId(r)) == null)) {
    await index.details(api, branch, refs);
  }
  return rows.map(index.enrich).toList();
}

// Catalog data is shared for registering and receiving products. Only copy
// product metadata when enriching a branch lot, never another lot's fields.
_Row _catalogMetadata(_Row item, String branch, List<_Row> refs) => {
  for (final key in const [
    'id',
    'product_id',
    'productId',
    'name',
    'mn_name',
    'mnName',
    'product_name',
    'product_mn_name',
    'product_display_name',
    'english_name',
    'en_name',
    'name_en',
    'code',
    'sku',
    'refNumber',
    'ref_number',
    'reference',
    'ref',
    'productCode',
    'barCode',
    'barcode',
    'product_code',
    'category_name',
    'category',
    'category_code',
    'categoryCode',
    'manufacturer_name',
    'supplier_name',
    'supplier_code',
    'partner_name',
    'image',
    'images',
    'main_image',
    'image_path',
    'description',
  ])
    if (item.containsKey(key)) key: item[key],
  if (item['barcode'] == null && item['barCode'] != null)
    'barcode': item['barCode'],
  if (item['name'] == null)
    'name':
        item['product_display_name'] ??
        item['product_name'] ??
        item['mnName'] ??
        item['mn_name'] ??
        item['product_mn_name'],
  if (_matchesBranch(item, branch, refs: refs)) 'branch_id': branch,
  if (item['variants'] is List)
    'variants': [
      for (final v in _asMapList(item['variants']))
        if (_matchesBranch(v, branch, refs: refs, allowUnscoped: true))
          _variantMetadata(v),
    ],
};

// A product reference may include variants from the full company catalogue.
// Keep reference dates separate from stock, batch and invoice fields.
_Row _variantMetadata(_Row v) => {
  if (_lotExpiry(v) case final date when date.isNotEmpty)
    'variant_expiration_date': date
  else if (_variantExpiry(v) case final date when date.isNotEmpty)
    'variant_expiration_date': date,
  for (final key in const [
    'id',
    'product_id',
    'productId',
    'variant_id',
    'variantId',
    'product_variant_id',
    'productVariantId',
    'name',
    'variant_name',
    'variantName',
    'code',
    'variant_code',
    'variantCode',
    'refNumber',
    'ref_number',
    'reference',
    'ref',
    'color',
    'colorName',
    'color_name',
    'colorCode',
    'color_code',
    'size',
    'sizeName',
    'size_name',
    'sizeCode',
    'size_code',
    'unit',
    'unitName',
    'unit_name',
    'unitCode',
    'unit_code',
    'sku',
    'barcode',
    'barCode',
    'weight',
  ])
    if (v.containsKey(key)) key: v[key],
};

Future<({List<_Row> products, String? warning})> _branchCatalog(
  OyudentApi api,
  String branch,
  List<_Row> refs,
) async {
  final query = 'no_paginate=1&branch_id=${Uri.encodeQueryComponent(branch)}';
  bool allowed(_Row row) =>
      _matchesBranch(row, branch, refs: refs, allowUnscoped: true);
  List<_Row> products;
  try {
    final body = await api.get('/product/list?$query&sort=-created_at,-id');
    if (body['data'] is! List || !allowed(body)) throw const FormatException();
    products = _asMapList(body).where(allowed).toList();
  } on Exception {
    return (
      products: <_Row>[],
      warning: 'Каталог ачаалагдсангүй. Зөвхөн салбарын үлдэгдэл харагдана.',
    );
  }
  // Some catalogue responses omit the variants. One branch-scoped lookup
  // fills all missing lists without making a separate call per product.
  final byProduct = <String, List<_Row>>{};
  String? warning;
  if (products.any((item) => _asMapList(item['variants']).isEmpty)) {
    try {
      final body = await api.get('/product/variant/list?$query');
      if (body['data'] is! List || !allowed(body))
        throw const FormatException();
      for (final row in _asMapList(body)) {
        final owner = (row['product_id'] ?? row['productId'] ?? '').toString();
        if (owner.isNotEmpty) (byProduct[owner] ??= []).add(row);
      }
    } on Exception {
      warning = 'Барааны зарим хувилбар ачаалагдсангүй. Дахин шинэчилнэ үү.';
    }
  }
  final result = <_Row>[];
  for (final item in products) {
    final id = (item['product_id'] ?? item['productId'] ?? item['id'] ?? '')
        .toString();
    final embedded = _asMapList(item['variants']);
    final variants = embedded.isNotEmpty
        ? embedded
        : byProduct[id] ?? const <_Row>[];
    final meta = _catalogMetadata(
      {...item, if (id.isNotEmpty) 'id': id, 'variants': variants},
      branch,
      refs,
    );
    if (variants.isNotEmpty &&
        (meta['variants'] as List).isEmpty &&
        meta['branch_id'] == null)
      continue;
    result.add(meta);
  }
  return (products: result, warning: warning);
}
