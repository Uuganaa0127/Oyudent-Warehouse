part of '../main.dart';

int _daysUntil(DateTime d) {
  final now = DateTime.now();
  return DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
}

DateTime? _warehouseExpiry(Map<String, dynamic> row) {
  final date = _normalizedExpiry(_lotExpiry(row));
  if (date == null) return null;
  if (date.length == 7) {
    final y = int.parse(date.substring(0, 4)), m = int.parse(date.substring(5));
    return DateTime(y, m + 1, 0);
  }
  return DateTime.tryParse(date);
}

String _stockCaption(Map<String, dynamic> row) => [
  Product.fromApi(row).name,
  for (final key in ['sku', 'size_name', 'color_name'])
    if ((row[key] ?? '').toString().isNotEmpty) row[key],
].join(' · ');

List<Widget> _expiryWidgets(
  List<Map<String, dynamic>> stock,
  int window,
  ValueChanged<int> select,
) {
  final active = stock.where((r) => _orderNumber(r['quantity']) > 0);
  final dated = <({Map<String, dynamic> row, DateTime date})>[];
  int missing = 0;
  for (final row in active) {
    final date = _warehouseExpiry(row);
    if (date == null) {
      missing++;
      continue;
    }
    dated.add((row: row, date: date));
  }
  dated.sort((a, b) => a.date.compareTo(b.date));
  final seen = <Object>{};
  final items = <Widget>[];
  for (final item in dated) {
    final r = item.row, days = _daysUntil(item.date);
    final id = (r['variant_id'] ?? r['product_variant_id'] ?? r['sku'])
        ?.toString();
    final firstUsable =
        days >= 0 &&
        id != null &&
        id.isNotEmpty &&
        seen.add((r['product_id'], id));
    if (window == 0 ? days >= 0 : days < 0 || days > window) continue;
    items.add(
      Card(
        child: ListTile(
          title: Text(_stockCaption(r)),
          subtitle: Text(
            [
              '${_opsDate(item.date)} · ${days < 0 ? '${-days} хоног хэтэрсэн' : '$days хоног үлдсэн'}',
              [
                if (_stockLot(r).isNotEmpty) _stockLot(r),
                if (r['warehouse_name'] != null) r['warehouse_name'],
                '${r['quantity']} ш',
              ].join(' · '),
              if (firstUsable) 'Эхэлж олгох лот',
            ].join('\n'),
          ),
        ),
      ),
    );
  }
  return [
    Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final n in [0, 30, 60, 90])
          ChoiceChip(
            label: Text(n == 0 ? 'Хэтэрсэн' : '$n хоног'),
            selected: window == n,
            onSelected: (_) => select(n),
          ),
      ],
    ),
    if (missing > 0) Text('Огноо бүртгээгүй үлдэгдлийн мөр: $missing'),
    if (items.isEmpty) const Text('Энэ хугацаанд тохирох үлдэгдэл алга.'),
    ...items,
  ];
}

class _TraceView extends StatefulWidget {
  const _TraceView({required this.hub, this.initialLot});
  final String? initialLot;
  final _OperationsHub hub;
  @override
  State<_TraceView> createState() => _TraceViewState();
}

class _TraceViewState extends State<_TraceView> {
  late final input = TextEditingController(text: widget.initialLot);
  bool busy = false;
  String status = '', lookup = '';
  List<String> balances = [], orders = [];
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> run() async {
    final code = input.text.trim().toLowerCase();
    if (code.isEmpty || busy) return;
    setState(() {
      busy = true;
      status = '';
      lookup = code;
      balances = [];
      orders = [];
    });
    final hub = widget.hub, api = hub.api;
    final stockHits = <String>[], orderHits = <String>[];
    try {
      if (api == null) {
        for (final l in hub.example.lots.where(
          (l) => l.lot.toLowerCase() == code,
        )) {
          stockHits.add(
            'Жишээ салбар · ${l.shelf} · ${l.name} · ${l.quantity} ш',
          );
        }
        for (final m in hub.example.moves.where(
          (m) => m.kind == 'Борлуулалт' && m.item.lot.toLowerCase() == code,
        )) {
          orderHits.add('${m.actor} · ${m.doc} · ${m.before - m.after} ш');
        }
      } else {
        for (final b in hub.branches) {
          if (!mounted) return;
          final rows = await _incomingStocks(api, b['id'].toString());
          for (final r in rows.where(
            (r) =>
                _stockLot(r).trim().toLowerCase() == code &&
                _orderNumber(r['quantity']) > 0,
          )) {
            stockHits.add(
              '${b['name'] ?? b['id']} · ${_stockCaption(r)} · ${r['warehouse_name'] ?? ''} · ${r['quantity']} ш',
            );
          }
        }
        if (!mounted) return;
        setState(() {
          balances = List.of(stockHits);
          status = 'Хүргэгдсэн баримтуудыг шалгаж байна…';
        });
        final response = await api.get(
          '/order/list?no_paginate=1&sort=-created_at,-id',
        );
        if (response['data'] is! List && response['items'] is! List)
          throw const FormatException('Захиалгын жагсаалт дутуу.');
        final allowed = hub.branches.map((b) => b['id'].toString()).toSet();
        final delivered = _asMapList(response)
            .where(
              (o) =>
                  o['status_code'] == 'ORDER_STATUS_DELIVERED' &&
                  (o['branch_id'] == null ||
                      allowed.contains(o['branch_id'].toString())),
            )
            .toList();
        for (int i = 0; i < delivered.length; i += 4) {
          if (!mounted) return;
          final batch = delivered.skip(i).take(4).toList();
          final details = await Future.wait(
            batch.map((o) => api.orderDetails(o['id'].toString())),
          );
          for (var j = 0; j < details.length; j++) {
            final order = {...batch[j], ...details[j]};
            if (order['status_code'] != 'ORDER_STATUS_DELIVERED' ||
                !allowed.contains(order['branch_id'].toString()))
              continue;
            for (final row in _asMapList(order['items'])) {
              final lot =
                  _readDispatchNote(row['note']).fields.lot ?? _stockLot(row);
              if (lot.trim().toLowerCase() != code) continue;
              orderHits.add(
                '${order['company_name'] ?? 'Харилцагч тодорхойгүй'} · ${order['invoice_number'] ?? order['id']} · ${_stockCaption(row)} · ${row['quantity']} ш',
              );
            }
          }
        }
      }
      if (mounted)
        setState(() {
          balances = stockHits;
          orders = orderHits;
          status = '';
        });
    } catch (e) {
      if (mounted)
        setState(() {
          balances = stockHits;
          orders = orderHits;
          status = 'Хайлт дутуу. Дахин шалгана уу. $e';
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      TextField(
        controller: input,
        enabled: !busy,
        decoration: InputDecoration(
          labelText: 'Лотын дугаар',
          hintText: widget.hub.api == null ? 'L-A201' : null,
          suffixIcon: cameraScanAvailable
              ? IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  tooltip: 'Лот уншуулах',
                  onPressed: () async {
                    final code = await scanCameraCode();
                    if (!mounted || code == null) return;
                    input.text = code;
                    await run();
                  },
                )
              : null,
        ),
        onSubmitted: (_) => run(),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: busy ? null : run,
        child: const Text('Лотоор хайх'),
      ),
      if (widget.hub.api == null)
        TextButton(
          onPressed: () {
            input.text = 'L-A201';
            run();
          },
          child: const Text('L-A201 жишээг хайх'),
        ),
      if (busy) const LinearProgressIndicator(),
      if (status.isNotEmpty) Text(status),
      if (lookup.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(
          'Салбарын үлдэгдэл · ${lookup.toUpperCase()}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final s in balances)
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(s),
          ),
        if (!busy && status.isEmpty && balances.isEmpty)
          const Text('Энэ лотын үлдэгдэл олдсонгүй.'),
        const SizedBox(height: 16),
        Text(
          'Хүргэгдсэн эмнэлэг, баримт',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final s in orders)
          ListTile(
            leading: const Icon(Icons.local_shipping_outlined),
            title: Text(s),
          ),
        if (!busy && status.isEmpty && orders.isEmpty)
          const Text('Лотыг тэмдэглэсэн хүргэлт олдсонгүй.'),
        const Text('Зөвхөн лотын дугаар бүртгэсэн хүргэлт харагдана.'),
      ],
    ],
  );
}
