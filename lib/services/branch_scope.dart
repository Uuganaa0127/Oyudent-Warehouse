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
    add(names, source['branch_name']);
    add(names, source['branchName']);
    final nested = source['branch'];
    if (nested is Map) {
      add(ids, nested['id']);
      add(ids, nested['branch_id']);
      add(names, nested['name']);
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

String _documentId(Map row, {bool outgoing = false}) {
  final id =
      row['id'] ??
      (outgoing
          ? row['order_id'] ?? row['orderId']
          : row['in_invoice_id'] ?? row['inInvoiceId']);
  return id?.toString().trim() ?? '';
}

Future<List<_Row>> _branchDocuments(
  OyudentApi api,
  String branch,
  List<_Row> refs, {
  bool outgoing = false,
}) async {
  if (branch.isEmpty) throw const FormatException('Салбар сонгоно уу.');
  final route = outgoing ? '/order/list' : '/in-invoice/list';
  final body = await api.get(
    '$route?no_paginate=1&sort=-created_at,-id&branch_id=${Uri.encodeQueryComponent(branch)}',
  );
  return [
    for (final doc in _asMapList(body))
      if (_atBranch(doc, branch, refs: refs))
        {
          ...doc,
          if (_documentId(doc, outgoing: outgoing).isNotEmpty)
            'id': _documentId(doc, outgoing: outgoing),
        },
  ];
}

// Available stock often has only an in_invoice_id. Resolve printed numbers
// once per branch, never by product, lot, or by looking at the other branch.
Future<List<_Row>> _withReceiptNumbers(
  OyudentApi api,
  String branch,
  List<_Row> refs,
  List<_Row> rows,
) async {
  if (!rows.any(
    (r) =>
        _invoiceNumber(r).isEmpty &&
        (_orderInvoiceId(r) ?? '').toString().isNotEmpty,
  )) {
    return rows;
  }
  final numbers = <String, Set<String>>{};
  try {
    for (final doc in await _branchDocuments(api, branch, refs)) {
      final id = _documentId(doc), number = _invoiceNumber(doc);
      if (id.isNotEmpty && number.isNotEmpty) (numbers[id] ??= {}).add(number);
    }
  } on Exception {
    // Users without receipt access can still count their own stock.
    return rows;
  }
  return [
    for (final r in rows)
      if (_invoiceNumber(r).isEmpty &&
          numbers[_orderInvoiceId(r)?.toString()]?.length == 1)
        {...r, 'invoice_number': numbers[_orderInvoiceId(r).toString()]!.single}
      else
        r,
  ];
}

// Catalog data is shared for registering and receiving products. Only copy
// product metadata when enriching a branch lot, never another lot's fields.
_Row _catalogMetadata(_Row item, String branch, List<_Row> refs) => {
  for (final key in const [
    'id',
    'product_id',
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
  if (_matchesBranch(item, branch, refs: refs)) 'branch_id': branch,
  if (item['variants'] is List)
    'variants': _asMapList(item['variants'])
        .where(
          (v) => _matchesBranch(v, branch, refs: refs, allowUnscoped: true),
        )
        .toList(),
};
