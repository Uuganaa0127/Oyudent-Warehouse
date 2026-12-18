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
String _invoiceTitle(_Row row) =>
    (row['invoice_number'] ?? row['id'] ?? 'Нэхэмжлэх').toString();
String _joinFields(Iterable<Object?> fields) => fields
    .where((v) => v != null && v.toString().trim().isNotEmpty)
    .join(' · ');
bool _atBranch(_Row row, String branch) =>
    row['branch_id'] == null || row['branch_id'].toString() == branch;

Future<List<_Row>> _invoiceLines(
  OyudentApi api,
  String branch,
  String id, {
  bool outgoing = false,
}) async {
  if (id.isEmpty) throw const FormatException('Баримтын дугаар дутуу.');
  if (outgoing) {
    final order = await api.orderDetails(id);
    if (!_atBranch(order, branch) ||
        (order['id'] != null && '${order['id']}' != id)) {
      throw const FormatException('Баримтын мэдээлэл зөрүүтэй байна.');
    }
    return _asMapList(order['items'])
        .where((r) => r['order_id'] == null || '${r['order_id']}' == id)
        .toList();
  }
  final data = await api.get(
    '/in-invoice/stock-detail/list?no_paginate=1&in_invoice_id=${Uri.encodeQueryComponent(id)}',
  );
  return _asMapList(data)
      .where(
        (r) =>
            _atBranch(r, branch) &&
            (r['in_invoice_id'] == null || '${r['in_invoice_id']}' == id),
      )
      .toList();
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

// Only use acquisition costs. A receipt can have several lots of one variant.
Future<_Valuation> _stockValue(
  OyudentApi api,
  String branch,
  List<_Row> rows,
) async {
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
      if (!_atBranch(r, branch)) continue;
      if (r['id'] != null) (byId['${r['id']}'] ??= []).add(r);
      if ((_orderInvoiceId(r) ?? '').toString().isNotEmpty)
        (byReceipt[key(r)] ??= []).add(r);
    }
  } catch (_) {
    result.missing += need.length;
    return result;
  }
  for (final row in need) {
    final id = row['stock_id'] ?? row['id'];
    final candidates =
        (id == null ? null : byId['$id']) ??
        byReceipt[key(row)] ??
        const <_Row>[];
    final costs = candidates
        .where((r) {
          for (final pair in [
            (row['product_id'], r['product_id']),
            (row['warehouse_id'], r['warehouse_id']),
            (
              row['variant_id'] ?? row['product_variant_id'],
              r['variant_id'] ?? r['product_variant_id'],
            ),
            (_orderInvoiceId(row), _orderInvoiceId(r)),
            (_stockLot(row), _stockLot(r)),
            (row['expiration_date'], r['expiration_date']),
          ]) {
            if ((pair.$1 ?? '').toString().isNotEmpty &&
                (pair.$2 ?? '').toString().isNotEmpty &&
                '${pair.$1}' != '${pair.$2}')
              return false;
          }
          return true;
        })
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
  });
  final OyudentApi api;
  final String branch;
  final List<_Row> rows;
  final VoidCallback onInvoices;
  @override
  State<_CostBanner> createState() => _CostBannerState();
}

class _CostBannerState extends State<_CostBanner> {
  late final value = _stockValue(widget.api, widget.branch, widget.rows);
  @override
  Widget build(BuildContext context) => FutureBuilder<_Valuation>(
    future: value,
    builder: (_, snap) {
      final v = snap.data;
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        decoration: BoxDecoration(
          color: _railColor,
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
                    style: const TextStyle(
                      color: Color(0xffafe4d8),
                      fontSize: 12,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      v?.value ?? 'Тооцоолж байна…',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                      ),
                    ),
                  ),
                  if (v != null && v.missing > 0)
                    Text(
                      '${v.missing} мөрийн өртөг дутуу',
                      style: const TextStyle(
                        color: Color(0xffffdc90),
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: widget.onInvoices,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white12,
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
    appBar: AppBar(title: Text(widget.title)),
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
