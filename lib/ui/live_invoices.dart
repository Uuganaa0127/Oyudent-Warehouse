part of '../main.dart';

typedef _Row = Map<String, dynamic>;

num? _amount(Object? value) {
  final n = num.tryParse('$value');
  return n != null && n.isFinite ? n : null;
}

String _mnt(num value) => '₮${_money(value.toDouble())}';
String _invoiceDate(_Row row) =>
    (row['invoice_date'] ?? row['in_invoice_date'] ?? row['created_at'] ?? '')
        .toString()
        .split('T')
        .first;

// The database ID is used for lookups only. A blank heading can still
// have a printed number in its embedded invoice or an alternate API field.
String _invoiceNumber(Map row, {bool header = false}) {
  const keys = [
    'invoice_number',
    'invoiceNumber',
    'invoice_no',
    'invoiceNo',
    'invoice_num',
    'invoiceNum',
    'in_invoice_number',
    'inInvoiceNumber',
    'in_invoice_no',
    'inInvoiceNo',
    'in_invoice_num',
    'inInvoiceNum',
    'out_invoice_number',
    'outInvoiceNumber',
    'out_invoice_no',
    'outInvoiceNo',
    'out_invoice_num',
    'outInvoiceNum',
  ];
  String read(Map source, List<String> fields) {
    for (final key in fields) {
      final value = source[key];
      if (value is! String && value is! num) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty &&
          text.toLowerCase() != 'null' &&
          text != '-' &&
          text != '—' &&
          text != _emptyId)
        return text;
    }
    return '';
  }

  final direct = read(row, keys);
  if (direct.isNotEmpty) return direct;
  for (final key in const [
    'invoice',
    'in_invoice',
    'inInvoice',
    'out_invoice',
    'outInvoice',
    'order',
  ]) {
    final doc = row[key];
    if (doc is! Map) continue;
    final number = read(
      doc,
      key == 'order' && !header ? keys : const [...keys, 'number', 'no'],
    );
    if (number.isNotEmpty) return number;
  }
  return header ? read(row, const ['number', 'no']) : '';
}

const _noInvoiceNumber = 'Нэхэмжлэхийн дугаар байхгүй';
String _invoiceTitle(Map row) {
  final number = _invoiceNumber(row);
  return number.isEmpty ? _noInvoiceNumber : number;
}

String _joinFields(Iterable<Object?> fields) => fields
    .where((v) => v != null && v.toString().trim().isNotEmpty)
    .join(' · ');
bool _atBranch(_Row row, String branch, {Iterable<_Row> refs = const []}) =>
    _matchesBranch(row, branch, refs: refs);

// Order items can inherit a verified parent branch. A flat stock-detail
// result needs its own branch or an explicit link to the requested receipt.
bool _lineBelongsToInvoice(
  _Row row,
  String branch,
  String id, {
  required Iterable<_Row> refs,
  required bool outgoing,
}) {
  final keys = outgoing
      ? const ['order_id', 'orderId', 'out_invoice_id', 'outInvoiceId']
      : _receiptIdFields;
  final docs = outgoing
      ? const ['order', 'out_invoice', 'outInvoice']
      : _receiptFields;
  final ids = [
    for (final key in keys) row[key],
    for (final key in docs)
      if (row[key] is Map) row[key]['id'],
  ];
  bool linked = false;
  for (final value in ids) {
    final ref = _linkedId([value]);
    if (ref == null) continue;
    if (ref != id) return false;
    linked = true;
  }
  return _matchesBranch(
    row,
    branch,
    allowUnscoped: outgoing || linked,
    refs: refs,
  );
}

Future<_Row> _orderAtBranch(
  OyudentApi api,
  String branch,
  String id, {
  Iterable<_Row> refs = const [],
  bool verifiedHeader = false,
}) async {
  _Row order;
  try {
    order = await api.orderDetails(id, branch: branch);
  } on FormatException {
    if (!verifiedHeader) rethrow;
    // Older POS servers accept only an order ID. Verify the response again.
    order = await api.orderDetails(id);
  }
  final ids = [
    order['id'],
    order['order_id'],
    order['orderId'],
  ].whereType<Object>();
  if (!_matchesBranch(
        order,
        branch,
        refs: refs,
        allowUnscoped: verifiedHeader && ids.isNotEmpty,
      ) ||
      ids.any((key) => key.toString() != id)) {
    throw const FormatException('Баримтын мэдээлэл зөрүүтэй байна.');
  }
  final number = _outgoingNumber(order);
  return {
    ...order,
    if (number.isNotEmpty) 'invoice_number': number,
    'items': [
      for (final item in _asMapList(order['items']))
        if (_lineBelongsToInvoice(item, branch, id, outgoing: true, refs: refs))
          if (number.isEmpty) item else {...item, 'invoice_number': number},
    ],
  };
}

Future<List<_Row>> _invoiceLines(
  OyudentApi api,
  String branch,
  String id, {
  bool outgoing = false,
  Iterable<_Row> refs = const [],
  String? transferFrom,
  String? transferOrder,
  VoidCallback? onPartial,
}) async {
  if (branch.trim().isEmpty || id.trim().isEmpty || id == 'null') {
    throw const FormatException('Салбар эсвэл баримтын мэдээлэл дутуу.');
  }

  if (outgoing) {
    final order = await _orderAtBranch(api, branch, id, refs: refs);
    return _asMapList(order['items']);
  }
  final path =
      '/in-invoice/stock-detail/list?no_paginate=1&in_invoice_id=${Uri.encodeQueryComponent(id)}';
  Future<List<_Row>> read({required bool scoped}) async {
    final data = await api.get(
      scoped ? '$path&branch_id=${Uri.encodeQueryComponent(branch)}' : path,
      allowPartial: onPartial != null,
    );
    if (data['partial'] == true) onPartial?.call();
    if (!_matchesBranch(data, branch, refs: refs, allowUnscoped: true))
      return [];
    final lines = _asMapList(data);
    // For a comparison even a same-branch row must identify this receipt.
    final requireLink =
        transferFrom != null ||
        !scoped ||
        lines.any((r) => (_orderInvoiceId(r) ?? '').isNotEmpty);
    return lines.where((line) {
      if (requireLink && _orderInvoiceId(line) != id) return false;
      if (_conflictingReceipt(line)) return false;
      final sender = _receiptSourceBranch(line);
      final sourceOrder = _receiptSourceOrder(line);
      if (sender != null && transferFrom != null && sender != transferFrom)
        return false;
      if (sourceOrder != null &&
          transferOrder != null &&
          sourceOrder != transferOrder)
        return false;
      final owner = _orderInvoiceId(line) == id ? _receiptOwner(line) : line;
      return _lineBelongsToInvoice(
        owner,
        branch,
        id,
        outgoing: false,
        refs: refs,
      );
    }).toList();
  }

  final lines = await read(scoped: true);
  if (lines.isNotEmpty || transferFrom == null) return lines;
  return read(scoped: false);
}

class _Valuation {
  num total = 0;
  int known = 0, missing = 0;
  String get label => missing == 0 ? 'Нийт өртөг' : 'Мэдэгдэж буй өртөг';
  String get value => known == 0 && missing > 0 ? 'Тодорхойгүй' : _mnt(total);
  void add(num? quantity, num? cost) {
    if (quantity == 0) return;
    if (cost == null || cost <= 0 || quantity == null) {
      missing++;
    } else {
      total += quantity * cost;
      known++;
    }
  }

  void combine(_Valuation other) {
    total += other.total;
    known += other.known;
    missing += other.missing;
  }
}

// A shelf assignment's own ID is not necessarily a stock ID.
String? _stockRowId(_Row row) => _linkedId([
  row['stock_id'],
  row['stockId'],
  row['stockID'],
  if (!row.containsKey('location_id') &&
      !row.containsKey('locationId') &&
      !row.containsKey('movement_id') &&
      !row.containsKey('movementId'))
    row['id'],
]);

bool _sameStockFields(_Row stock, _Row detail) {
  String? variant(_Row r) => _linkedId([
    r['variant_id'],
    r['product_variant_id'],
    r['variantId'],
    r['productVariantId'],
  ]);
  for (final pair in [
    (
      stock['product_id'] ?? stock['productId'],
      detail['product_id'] ?? detail['productId'],
    ),
    (
      stock['warehouse_id'] ?? stock['warehouseId'],
      detail['warehouse_id'] ?? detail['warehouseId'],
    ),
    (variant(stock), variant(detail)),
    (_orderInvoiceId(stock), _orderInvoiceId(detail)),
    (_invoiceNumber(stock), _invoiceNumber(detail)),
    (_stockLot(stock), _stockLot(detail)),
    (_lotExpiry(stock), _lotExpiry(detail)),
  ]) {
    if ((pair.$1 ?? '').toString().isNotEmpty &&
        (pair.$2 ?? '').toString().isNotEmpty &&
        '${pair.$1}' != '${pair.$2}')
      return false;
  }
  return true;
}

// Only use acquisition costs. A receipt can have several lots of one variant.
Future<_Valuation> _stockValue(
  OyudentApi api,
  String branch,
  List<_Row> rows, {
  Iterable<_Row> refs = const [],
}) async {
  final result = _Valuation();
  final need = <_Row>[];
  for (final row in rows) {
    final qty = _amount(row['quantity']);
    final cost = _amount(row['unit_cost']);
    if (qty != 0 &&
        (cost == null || cost <= 0) &&
        (row['stock_id'] != null ||
            row['id'] != null ||
            (_orderInvoiceId(row) ?? '').toString().isNotEmpty)) {
      need.add(row);
    } else {
      result.add(qty, cost);
    }
  }
  if (need.isEmpty) return result;
  final byId = <String, List<_Row>>{};
  final byReceipt = <Object, List<_Row>>{};
  Object key(_Row r) => ('${_orderInvoiceId(r)}', _incomingKey(r));
  try {
    final data = await api.get(
      '/in-invoice/stock-detail/list?no_paginate=1&branch_id=${Uri.encodeQueryComponent(branch)}',
    );
    for (final r in _asMapList(data)) {
      if (!_atBranch(r, branch, refs: refs)) continue;
      if (_stockRowId(r) case final id?) (byId[id] ??= []).add(r);
      if ((_orderInvoiceId(r) ?? '').toString().isNotEmpty)
        (byReceipt[key(r)] ??= []).add(r);
    }
  } catch (_) {
    result.missing += need.length;
    return result;
  }
  for (final row in need) {
    final id = _stockRowId(row);
    final candidates =
        (id == null ? null : byId[id]) ?? byReceipt[key(row)] ?? const <_Row>[];
    final costs = candidates
        .where((r) => _sameStockFields(row, r))
        .map((r) => _amount(r['unit_cost']))
        .toSet();
    result.add(
      _amount(row['quantity']),
      costs.length == 1 ? costs.single : null,
    );
  }
  return result;
}

class _CostBanner extends StatefulWidget {
  const _CostBanner({
    super.key,
    required this.api,
    required this.branch,
    required this.rows,
    required this.onInvoices,
    this.refs = const [],
  });
  final OyudentApi api;
  final String branch;
  final List<_Row> rows;
  final Iterable<_Row> refs;
  final VoidCallback onInvoices;
  @override
  State<_CostBanner> createState() => _CostBannerState();
}

class _CostBannerState extends State<_CostBanner> {
  late final value = _stockValue(
    widget.api,
    widget.branch,
    widget.rows,
    refs: widget.refs,
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<_Valuation>(
    future: value,
    builder: (_, snap) {
      final v = snap.data;
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xffd9f8f3), Color(0xffe3f5ff), Color(0xffeee9ff)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xffa2cfd9)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v?.label ?? 'Нийт өртөг',
                    style: const TextStyle(color: green, fontSize: 12),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      v?.value ?? 'Тооцоолж байна…',
                      style: const TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 22,
                        fontFeatures: [ui.FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (v != null && v.missing > 0)
                    Text(
                      '${v.missing} мөрийн өртөг дутуу',
                      style: const TextStyle(color: warningInk, fontSize: 12),
                    ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: widget.onInvoices,
              style: TextButton.styleFrom(
                foregroundColor: aquaGlow,
                backgroundColor: inputSurface,
                side: const BorderSide(color: lineColor),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: const Text('Нэхэмжлэх'),
            ),
          ],
        ),
      );
    },
  );
}

class _InvoiceProducts extends StatefulWidget {
  const _InvoiceProducts({
    required this.title,
    required this.info,
    required this.load,
    this.incoming = false,
  });
  final String title, info;
  final Future<List<_Row>> Function() load;
  final bool incoming;
  @override
  State<_InvoiceProducts> createState() => _InvoiceProductsState();
}

class _InvoiceProductsState extends State<_InvoiceProducts> {
  late Future<List<_Row>> future = widget.load();
  num? quantity(_Row row) => _amount(
    widget.incoming
        ? row['first_quantity'] ?? row['quantity']
        : row['quantity'],
  );
  num? gross(_Row row) =>
      _amount(row['gross_line_after'] ?? row['gross_line_total']);
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: widget.title != _noInvoiceNumber
          ? Text(widget.title)
          : FutureBuilder<List<_Row>>(
              future: future,
              builder: (_, snapshot) {
                final numbers = (snapshot.data ?? const <_Row>[])
                    .map(_invoiceNumber)
                    .where((value) => value.isNotEmpty)
                    .toSet();
                return Text(
                  numbers.length == 1 ? numbers.single : widget.title,
                );
              },
            ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: FutureBuilder<List<_Row>>(
            future: future,
            builder: (_, snapshot) {
              if (snapshot.hasError)
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Барааны жагсаалтыг татаж чадсангүй.'),
                    TextButton(
                      onPressed: () => setState(() => future = widget.load()),
                      child: const Text('Дахин оролдох'),
                    ),
                  ],
                );
              if (!snapshot.hasData) return const CircularProgressIndicator();
              final rows = snapshot.data!;
              if (rows.isEmpty) return const Text('Баримтын бараа олдсонгүй.');
              final valuation = _Valuation();
              num amount = 0, units = 0;
              for (final r in rows) {
                valuation.add(quantity(r), _amount(r['unit_cost']));
                units += quantity(r) ?? 0;
                amount += gross(r) ?? 0;
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length + 1,
                separatorBuilder: (_, i) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  if (i == 0)
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _softGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.info,
                            style: const TextStyle(
                              color: _accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            _joinFields([
                              '${rows.length} мөр',
                              if (rows.every((r) => quantity(r) != null))
                                '${_stockText(units)} ш',
                              if (!widget.incoming &&
                                  rows.every((r) => gross(r) != null))
                                _mnt(amount),
                            ]),
                          ),
                          if (widget.incoming)
                            Text(
                              '${valuation.label} · ${valuation.value}${valuation.missing == 0 ? "" : " · ${valuation.missing} мөр дутуу"}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                    );
                  final r = rows[i - 1];
                  final q = quantity(r);
                  final lot =
                      _readDispatchNote(r['note']).fields.lot ?? _stockLot(r);
                  final cost = _amount(r['unit_cost']);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    title: Text(
                      _stockCaption(r),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      _joinFields([
                        r['warehouse_name'],
                        if (lot.isNotEmpty) 'Лот $lot',
                        _lotExpiry(r).split('T').first,
                        if (widget.incoming && cost != null && cost > 0)
                          'Нэгж өртөг ${_mnt(cost)}',
                        if (!widget.incoming && gross(r) != null)
                          _mnt(gross(r)!),
                      ]),
                    ),
                    trailing: Text(
                      q == null ? '—' : '${_stockText(q)} ш',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: _accent,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ),
  );
}
