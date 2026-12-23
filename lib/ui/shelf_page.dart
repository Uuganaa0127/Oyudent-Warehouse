part of '../main.dart';

typedef _ShelfRow = Map<String, dynamic>;

// The location API returns a flat list, separate from the warehouse list.
// Validate both ownership and the warehouse link before presenting a shelf.
typedef _ShelfData = ({
  List<_ShelfRow> warehouses,
  List<_ShelfRow> places,
  List<_ShelfRow> rows,
  List<_ShelfRow> history,
});

Future<_ShelfData> _loadShelfData(
  OyudentApi api,
  String branch,
  List<_Row> refs,
) async {
  if (branch.trim().isEmpty) throw const FormatException('Салбар сонгоно уу.');
  final response = await api.get(
    '/warehouse/locations?branch_id=${Uri.encodeQueryComponent(branch)}',
  );
  final data = response['data'];
  bool allowed(Map row) =>
      _matchesBranch(row, branch, refs: refs, allowUnscoped: true);
  if (!allowed(response) ||
      data is! Map ||
      !allowed(data) ||
      data['warehouses'] is! List ||
      (data['locations'] != null && data['locations'] is! List)) {
    throw const FormatException('Агуулах, тавиурын жагсаалт ирсэнгүй.');
  }
  String id(Object? value) => value?.toString().trim() ?? '';
  // Older servers leave the warehouse and shelf references unscoped,
  // returning ownership only on their balance or movement rows.
  final byWarehouse = <String, Set<bool>>{},
      byLocation = <(String, String), Set<bool>>{};
  final records = {
    for (final field in ['locations', 'rows', 'history'])
      field: _asMapList(data[field]),
  };
  for (final group in records.entries) {
    for (final row in group.value) {
      final belongs = _matchesBranch(row, branch, refs: refs);
      if (!belongs && allowed(row)) continue;
      final warehouse = id(row['warehouse_id'] ?? row['warehouseId']);
      final location = id(
        group.key == 'locations'
            ? row['id']
            : (row['location_id'] ?? row['locationId']),
      );
      if (warehouse.isEmpty) continue;
      (byWarehouse[warehouse] ??= {}).add(belongs);
      if (location.isNotEmpty)
        (byLocation[(warehouse, location)] ??= {}).add(belongs);
    }
  }
  bool foreignOnly(Set<bool>? membership) =>
      membership?.contains(false) == true && !membership!.contains(true);
  final selected = refs.where((b) => b['id'].toString() == branch).firstOrNull;
  final site = selected == null ? null : _siteName(selected);
  final warehouseIds = <String>{};
  final warehouses = <_ShelfRow>[];
  for (final w in _asMapList(data['warehouses']).where(allowed)) {
    final key = id(w['id'] ?? w['warehouse_id'] ?? w['warehouseId']);
    if (!_matchesBranch(w, branch, refs: refs)) {
      final label = _siteName(w);
      if (foreignOnly(byWarehouse[key]) ||
          (site != null && label != null && label != site))
        continue;
    }
    if (key.isEmpty || !warehouseIds.add(key)) continue;
    warehouses.add({...w, 'id': key, 'name': w['name']?.toString() ?? key});
  }
  Iterable<_ShelfRow> scoped(String field) sync* {
    for (final row in records[field]!.where(allowed)) {
      final warehouse = id(row['warehouse_id'] ?? row['warehouseId']);
      if (!warehouseIds.contains(warehouse)) continue;
      final location = id(row['location_id'] ?? row['locationId']);
      final explicit = _matchesBranch(row, branch, refs: refs);
      if (!explicit) {
        final key = field == 'locations' ? id(row['id']) : location;
        final membership = byLocation[(warehouse, key)];
        if (foreignOnly(membership)) continue;
        // Never attribute anonymous stock on a mixed ledger to the active branch.
        if (field != 'locations' &&
            byWarehouse[warehouse]?.contains(false) == true &&
            (membership?.contains(true) != true || membership!.contains(false)))
          continue;
      }
      final expiry = _lotExpiry(row);
      yield {
        ...row,
        if (expiry.isNotEmpty) 'expiration_date': expiry,
        'warehouse_id': warehouse,
        if (field == 'rows') 'location_id': location.isEmpty ? null : location,
        if (field == 'history') 'movement_id': row['movement_id'] ?? row['id'],
        if (row['stock_id'] == null)
          'stock_id': row['stockId'] ?? row['stockID'],
        if (field != 'locations' && row['product'] == null)
          'product': row['product_name'] ?? row['productName'],
        if (field != 'locations' && row['warehouse'] == null)
          'warehouse': row['warehouse_name'] ?? row['warehouseName'],
        if (field == 'rows' && row['qty'] == null) 'qty': row['quantity'],
      };
    }
  }

  final places = <String, _ShelfRow>{};
  for (final p in scoped('locations')) {
    final key = id(p['id']), code = id(p['code']);
    if (key.isEmpty || code.isEmpty) continue;
    places[key] = {...p, 'id': key, 'code': code};
  }
  return (
    warehouses: warehouses,
    places: places.values.toList(),
    rows: scoped('rows')
        .where(
          (row) =>
              row['location_id'] == null ||
              places[row['location_id']]?['warehouse_id'] ==
                  row['warehouse_id'],
        )
        .toList(),
    history: scoped('history').toList(),
  );
}

class ShelfPage extends StatefulWidget {
  const ShelfPage({
    super.key,
    required this.api,
    required this.branch,
    this.branches = const [],
    this.stock = const [],
    this.count = false,
    this.history = false,
    this.embedded = false,
    this.onInvoice,
    this.onChanged,
  });
  final OyudentApi api;
  final String branch;
  final List<_Row> branches, stock;
  final bool count, history, embedded;
  final Future<void> Function()? onInvoice;
  final VoidCallback? onChanged;
  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  final search = TextEditingController();
  List<_ShelfRow> places = [], warehouses = [], rows = [], history = [];
  String warehouse = '', location = '', error = '';
  bool loading = true, saving = false;
  int revision = 0;
  late bool log = widget.history;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(ShelfPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.branch == oldWidget.branch) return;
    search.clear();
    log = widget.history;
    saving = false;
    warehouse = location = '';
    places = warehouses = rows = history = [];
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String get scope => 'branch_id=${Uri.encodeQueryComponent(widget.branch)}';
  String get branchName {
    final branch = widget.branches
        .where((b) => b['id'].toString() == widget.branch)
        .firstOrNull;
    return (branch?['name'] ?? branch?['branch_name'] ?? widget.branch)
        .toString();
  }

  // Location rows frequently expose only stock_id. Reuse the already
  // scoped receipt number if that exact stock ID identifies one document.
  List<_ShelfRow> receiptRows(List<_ShelfRow> source) {
    final index = _ReceiptIndex();
    for (final row in widget.stock) {
      if (_matchesBranch(row, widget.branch, refs: widget.branches)) {
        index.stock(row);
      }
    }
    return source.map(index.enrich).toList();
  }

  Future<void> load({String? selectName}) async {
    final request = ++revision;
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final data = await _loadShelfData(
        widget.api,
        widget.branch,
        widget.branches,
      );
      if (!mounted || request != revision) return;
      final linked = receiptRows([...data.rows, ...data.history]);
      final stocks =
          widget.branches.isEmpty &&
              linked.every((row) => _orderInvoiceId(row) == null)
          ? linked
          : await _withReceiptNumbers(
              widget.api,
              widget.branch,
              widget.branches,
              linked,
            );
      if (!mounted || request != revision) return;
      places = data.places;
      warehouses = data.warehouses;
      rows = stocks.take(data.rows.length).toList();
      history = stocks.skip(data.rows.length).toList();
      if (selectName != null) {
        final matches = warehouses.where(
          (w) =>
              w['name']?.toString().trim().toLowerCase() ==
              selectName.toLowerCase(),
        );
        warehouse = matches.length == 1 ? matches.first['id'].toString() : '';
        location = '';
        search.clear();
        log = false;
      }
      if (!warehouses.any((w) => w['id'] == warehouse)) warehouse = '';
      if (location != '-' &&
          !options(warehouse).any((p) => p['id'] == location))
        location = '';
    } catch (e) {
      if (request == revision) error = e.toString();
    } finally {
      if (mounted && request == revision) setState(() => loading = false);
    }
  }

  Future<void> save(_ShelfRow body) async {
    if (saving) return;
    final selectedBranch = widget.branch;
    setState(() => saving = true);
    try {
      final count = body['kind'] == 'count';
      if (count) {
        final reply = await widget.api.counts(
          widget.branch,
          rows: [
            {
              'stock_id': body['stock_id'],
              'location_id': body['from_id'],
              'expected': body['expected'],
              'counted': body['quantity'],
              if (body['expiration_date'] != null)
                'expiration_date': body['expiration_date'],
              'at': DateTime.now().toUtc().toIso8601String(),
            },
          ],
        );
        if (reply['data']?['id'] == null)
          throw const FormatException('Тайлан хадгалагдсангүй.');
      } else {
        await widget.api.post('/warehouse/locations?$scope', body);
      }
      if (!mounted || selectedBranch != widget.branch) return;
      widget.onChanged?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(count ? 'Батлуулахаар илгээлээ.' : 'Хадгаллаа')),
      );
      await load();
    } catch (e) {
      if (mounted && selectedBranch == widget.branch)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted && selectedBranch == widget.branch)
        setState(() => saving = false);
    }
  }

  List<_ShelfRow> options(String w) =>
      places.where((p) => w.isEmpty || p['warehouse_id'] == w).toList();
  String name(dynamic id) =>
      warehouses.where((w) => w['id'] == id).firstOrNull?['name'] ?? '';
  Future<void> createWarehouse() async {
    final selectedBranch = widget.branch;
    var title = '', address = '';
    var submitting = false;
    String? issue;
    final created = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final duplicate =
              title.isNotEmpty &&
              warehouses.any(
                (w) =>
                    w['name'].toString().trim().toLowerCase() ==
                    title.toLowerCase(),
              );
          return PopScope(
            canPop: !submitting,
            child: AlertDialog(
              scrollable: true,
              title: const Text('Агуулах нэмэх'),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      autofocus: true,
                      enabled: !submitting,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Агуулахын нэр',
                        errorText: duplicate
                            ? 'Энэ нэртэй агуулах байна.'
                            : null,
                      ),
                      onChanged: (v) => update(() {
                        title = v.trim();
                        issue = null;
                      }),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      enabled: !submitting,
                      decoration: const InputDecoration(
                        labelText: 'Байршил / хаяг',
                      ),
                      onChanged: (v) => update(() {
                        address = v.trim();
                        issue = null;
                      }),
                    ),
                    if (submitting) const LinearProgressIndicator(),
                    if (issue != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          issue!,
                          style: const TextStyle(color: errorInk),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting ? null : () => Navigator.pop(ctx),
                  child: const Text('Цуцлах'),
                ),
                FilledButton(
                  onPressed: submitting || title.isEmpty || duplicate
                      ? null
                      : () async {
                          update(() {
                            submitting = true;
                            issue = null;
                          });
                          try {
                            if (!mounted || selectedBranch != widget.branch) {
                              if (ctx.mounted) Navigator.pop(ctx);
                              return;
                            }
                            await widget.api.post('/warehouse/?$scope', {
                              'id': '',
                              'code': '',
                              'name': title,
                              'address': address,
                            });
                            if (ctx.mounted) Navigator.pop(ctx, title);
                          } catch (e) {
                            if (ctx.mounted)
                              update(() {
                                submitting = false;
                                issue =
                                    e is TimeoutException ||
                                        e is http.ClientException
                                    ? 'Хариу ирсэнгүй. Дахин хадгалахаас өмнө жагсаалтыг шинэчилж шалгана уу.'
                                    : e.toString().replaceFirst(
                                        'Exception: ',
                                        '',
                                      );
                              });
                          }
                        },
                  child: const Text('Хадгалах'),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (!mounted || created == null || selectedBranch != widget.branch) return;
    widget.onChanged?.call();
    await load(selectName: created);
    if (mounted && selectedBranch == widget.branch)
      _notice(context, '$created · Агуулах бүртгэгдлээ.');
  }

  Widget warehouseActions() {
    final locked = saving || loading;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: locked || error.isNotEmpty ? null : createWarehouse,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Агуулах нэмэх'),
          ),
          OutlinedButton.icon(
            onPressed: locked || error.isNotEmpty || warehouses.isEmpty
                ? null
                : () => edit(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Тавиур нэмэх'),
          ),
          if (widget.onInvoice != null)
            FilledButton.tonalIcon(
              onPressed: saving ? null : widget.onInvoice,
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('AI нэхэмжлэх таних'),
            ),
          IconButton(
            tooltip: 'Захиалга бэлтгэх',
            onPressed: locked || error.isNotEmpty ? null : pickOrder,
            icon: const Icon(Icons.checklist),
          ),
          IconButton(
            tooltip: 'Шинэчлэх',
            onPressed: locked ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  Widget warehouseSelector() => Container(
    width: double.infinity,
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final w in <_ShelfRow>[
          {'id': '', 'name': 'Бүх агуулах'},
          ...warehouses,
        ])
          ChoiceChip(
            selected: warehouse == w['id'],
            showCheckmark: false,
            avatar: Icon(
              w['id'] == '' ? Icons.apps : Icons.warehouse_outlined,
              size: 18,
              color: warehouse == w['id'] ? green : muted,
            ),
            label: Text(w['name'].toString(), overflow: TextOverflow.ellipsis),
            selectedColor: activeSurface,
            labelStyle: TextStyle(
              color: warehouse == w['id'] ? green : ink,
              fontWeight: FontWeight.w600,
            ),
            onSelected: (_) => setState(() {
              warehouse = w['id'].toString();
              location = '';
            }),
          ),
      ],
    ),
  );
  Future<void> edit([_ShelfRow? p]) async {
    final selectedBranch = widget.branch;
    var w = p?['warehouse_id'] ?? warehouse;
    String code = p?['code'] ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          scrollable: true,
          title: Text(p == null ? 'Тавиур нэмэх' : 'Код засах'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: w == '' ? null : w,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Агуулах'),
                items: [
                  for (final v in warehouses)
                    DropdownMenuItem(
                      value: v['id'] as String,
                      child: Text(v['name']),
                    ),
                ],
                onChanged: p != null ? null : (v) => refresh(() => w = v),
              ),
              TextFormField(
                initialValue: code,
                maxLength: 64,
                decoration: const InputDecoration(
                  labelText: 'Тавиурын код',
                  hintText: 'A-01',
                ),
                onChanged: (v) => refresh(() => code = v.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Цуцлах'),
            ),
            FilledButton(
              onPressed: w == '' || code.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Хадгалах'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted && selectedBranch == widget.branch)
      await save({
        'kind': 'save',
        'warehouse_id': w,
        'code': code,
        if (p != null) 'id': p['id'],
      });
  }

  Future<void> action(_ShelfRow r, bool count) async {
    final selectedBranch = widget.branch;
    String? dest;
    final initialExpiry = _normalizedExpiry(_lotExpiry(r)) ?? '';
    String? expiry = initialExpiry;
    String qty = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final n = num.tryParse(qty);
          final valid =
              n != null &&
              n.isFinite &&
              (count
                  ? n >= 0 && expiry != null
                  : dest != null && n > 0 && n <= (_amount(r['qty']) ?? 0));
          return AlertDialog(
            title: Text(count ? 'Тооллого бүртгэх' : 'Байршил шилжүүлэх'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "${r['product']} · ${r['warehouse']} · ${r['code'] ?? 'Оноогоогүй'} · ${r['qty']} ш",
                  ),
                  if (_invoiceNumber(r).isNotEmpty)
                    Text(
                      'Нэхэмжлэх № ${_invoiceNumber(r)}',
                      style: const TextStyle(color: _accent),
                    ),
                  if (!count)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Хүлээн авах тавиур',
                      ),
                      items: [
                        if (r['location_id'] != null)
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Оноогоогүй'),
                          ),
                        for (final p in options(r['warehouse_id']))
                          if (p['id'] != r['location_id'])
                            DropdownMenuItem(
                              value: p['id'] as String,
                              child: Text(p['code']),
                            ),
                      ],
                      onChanged: (v) => refresh(() => dest = v),
                    ),
                  TextField(
                    key: const Key('shelf-qty'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: count ? 'Тоолсон хэмжээ' : 'Шилжүүлэх хэмжээ',
                    ),
                    onChanged: (v) => refresh(() => qty = v.trim()),
                  ),
                  if (count) ...[
                    const SizedBox(height: 18),
                    _CountExpiryField(
                      initial: initialExpiry,
                      onChanged: (date) => refresh(() => expiry = date),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Админ батлахад энэ тавиурын зөрүүгээр үлдэгдэл засагдана.',
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Цуцлах'),
              ),
              FilledButton(
                onPressed: valid ? () => Navigator.pop(ctx, true) : null,
                child: const Text('Хадгалах'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted && selectedBranch == widget.branch)
      await save({
        'kind': count ? 'count' : 'move',
        'stock_id': r['stock_id'],
        'from_id': r['location_id'],
        'to_id': dest == '' ? null : dest,
        'quantity': qty,
        if (count && expiry?.isNotEmpty == true) 'expiration_date': expiry,
        'expected': r['qty'],
      });
  }

  Future<void> pickOrder() async {
    final selectedBranch = widget.branch;
    setState(() => saving = true);
    try {
      final list = await widget.api.get(
        '/order/list?no_paginate=1&sort=-created_at,-id&status_code=ORDER_STATUS_PENDING&branch_id=${Uri.encodeQueryComponent(widget.branch)}',
      );
      if (!mounted || selectedBranch != widget.branch) return;
      final pending = _asMapList(list)
          .where(
            (r) =>
                _matchesBranch(r, widget.branch, refs: widget.branches) &&
                _documentId(r, outgoing: true).isNotEmpty &&
                r['status_code'] == 'ORDER_STATUS_PENDING',
          )
          .toList();
      final order = await showDialog<_ShelfRow>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Бэлтгэх захиалга'),
          children: [
            if (pending.isEmpty)
              const ListTile(title: Text('Хүлээгдэж буй захиалга алга')),
            for (final o in pending)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, o),
                child: Text(_joinFields([_invoiceTitle(o), o['company_name']])),
              ),
          ],
        ),
      );
      if (order == null || !mounted || selectedBranch != widget.branch) return;
      final detail = await _orderAtBranch(
        widget.api,
        widget.branch,
        _documentId(order, outgoing: true),
        refs: widget.branches,
      );
      if (detail['status_code'] != 'ORDER_STATUS_PENDING')
        throw const FormatException('Захиалга өөрчлөгдсөн байна.');
      if (!mounted || selectedBranch != widget.branch) return;
      await load();
      if (!mounted || selectedBranch != widget.branch || error.isNotEmpty)
        return;
      final plan = shelfPickPlan(rows, _asMapList(detail['items']));
      final checked = <int>{};
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
            title: Text('Бэлтгэх · ${_invoiceTitle(order)}'),
            content: SizedBox(
              width: 520,
              child: ListView(
                shrinkWrap: true,
                children: [
                  const Text(
                    'FIFO санал · Бараа нөөцлөхгүй. Чагтлахад зарлага үүсэхгүй.',
                  ),
                  for (final (i, r) in plan.indexed)
                    CheckboxListTile(
                      value: checked.contains(i),
                      onChanged: r['missing'] == true
                          ? null
                          : (v) => refresh(() {
                              if (v == true) {
                                checked.add(i);
                              } else {
                                checked.remove(i);
                              }
                            }),
                      title: Text(
                        "${r['warehouse']} · ${r['code'] ?? 'Оноогоогүй'} · ${r['take']} ш",
                      ),
                      subtitle: Text(
                        [
                          r['product'],
                          r['batch_number'],
                          if (r['expiration_date'] != null &&
                              !r['expiration_date'].toString().startsWith(
                                '0001',
                              ))
                            _displayApiDate(r['expiration_date']),
                          r['warning'],
                        ].whereType<String>().join(' · '),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Хаах'),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted && selectedBranch == widget.branch)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted && selectedBranch == widget.branch)
        setState(() => saving = false);
    }
  }

  void scan(String value) {
    final p = places.where((p) => p['id'] == value.trim()).firstOrNull;
    setState(() {
      if (p != null) {
        warehouse = p['warehouse_id'];
        location = p['id'];
        search.clear();
        log = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = places.where((p) => p['id'] == location).firstOrNull;
    final q = search.text.trim().toLowerCase();
    final list = (log ? history : rows)
        .where(
          (r) =>
              (warehouse == '' || warehouse == r['warehouse_id']) &&
              (location == '' ||
                  (log
                      ? (r['source'] == selected?['code'] ||
                            r['destination'] == selected?['code'])
                      : (r['location_id'] ?? '-') == location)) &&
              [
                r['product'],
                r['barcode'],
                r['sku'],
                r['batch_number'],
                _invoiceNumber(r),
                r['code'],
                r['warehouse'],
                r['source'],
                r['destination'],
              ].join(' ').toLowerCase().contains(q),
        )
        .toList();
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.count ? 'Тавиурын тооллого' : 'Тавиурын байршил',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    branchName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _subtle, fontSize: 12),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: "Захиалга бэлтгэх",
                  icon: const Icon(Icons.checklist),
                  onPressed: loading || saving ? null : pickOrder,
                ),
                IconButton(
                  onPressed: loading || saving ? null : load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
      resizeToAvoidBottomInset: !widget.embedded,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.embedded && MediaQuery.viewInsetsOf(context).bottom == 0)
            warehouseActions(),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != ''
                ? Center(child: Text(error))
                : AbsorbPointer(
                    absorbing: saving,
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                if (widget.embedded)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '$branchName · ${warehouses.length} агуулах',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${list.length} мөр',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: _accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (widget.embedded) warehouseSelector(),
                                if (warehouses.isEmpty)
                                  const Text('Эхлээд агуулах нэмнэ үү.'),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 10,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (!widget.embedded)
                                      SizedBox(
                                        width: 220,
                                        child: DropdownButtonFormField<String>(
                                          key: ValueKey('w$warehouse'),
                                          initialValue: warehouse,
                                          isExpanded: true,
                                          items: [
                                            const DropdownMenuItem(
                                              value: '',
                                              child: Text('Бүх агуулах'),
                                            ),
                                            for (final w in warehouses)
                                              DropdownMenuItem(
                                                value: w['id'] as String,
                                                child: Text(w['name']),
                                              ),
                                          ],
                                          onChanged: (v) => setState(() {
                                            warehouse = v!;
                                            location = '';
                                          }),
                                        ),
                                      ),
                                    SizedBox(
                                      width: 240,
                                      child: DropdownButtonFormField<String>(
                                        key: ValueKey('l$location'),
                                        initialValue: location,
                                        isExpanded: true,
                                        items: [
                                          const DropdownMenuItem(
                                            value: '',
                                            child: Text('Бүх тавиур'),
                                          ),
                                          if (!log)
                                            const DropdownMenuItem(
                                              value: '-',
                                              child: Text('Оноогоогүй'),
                                            ),
                                          for (final p in options(warehouse))
                                            DropdownMenuItem(
                                              value: p['id'] as String,
                                              child: Text(
                                                "${name(p['warehouse_id'])} · ${p['code']}",
                                              ),
                                            ),
                                        ],
                                        onChanged: (v) => setState(() {
                                          location = v!;
                                          if (v != '' && v != '-')
                                            warehouse = places.firstWhere(
                                              (p) => p['id'] == v,
                                            )['warehouse_id'];
                                        }),
                                      ),
                                    ),
                                    if (!widget.embedded)
                                      FilledButton.icon(
                                        onPressed: warehouses.isEmpty
                                            ? null
                                            : () => edit(),
                                        icon: const Icon(Icons.add),
                                        label: const Text('Тавиур нэмэх'),
                                      ),
                                    if (selected != null) ...[
                                      IconButton(
                                        tooltip: 'Засах',
                                        onPressed: () => edit(selected),
                                        icon: const Icon(Icons.edit),
                                      ),
                                      if (kIsWeb)
                                        TextButton.icon(
                                          onPressed: () {
                                            if (!printShelf(
                                              location,
                                              "${name(warehouse)} · ${selected['code']}",
                                            ))
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        'Шинэ цонх нээх эрх өгнө үү.',
                                                      ),
                                                    ),
                                                  );
                                          },
                                          icon: const Icon(Icons.print),
                                          label: const Text('QR хэвлэх'),
                                        ),
                                    ],
                                    TextButton.icon(
                                      onPressed: () => setState(() {
                                        log = !log;
                                        if (location == '-') location = '';
                                      }),
                                      icon: const Icon(Icons.history),
                                      label: Text(
                                        log
                                            ? 'Үлдэгдэл'
                                            : 'Түүх · ${history.length}',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: search,
                                  onChanged: scan,
                                  decoration: InputDecoration(
                                    labelText: 'Бараа, баркод, лот, тавиур, №',
                                    prefixIcon: const Icon(Icons.search),
                                    suffixIcon: search.text.isNotEmpty
                                        ? IconButton(
                                            tooltip: 'Хайлт арилгах',
                                            onPressed: () =>
                                                setState(search.clear),
                                            icon: const Icon(Icons.close),
                                          )
                                        : cameraScanAvailable
                                        ? IconButton(
                                            icon: const Icon(
                                              Icons.qr_code_scanner,
                                            ),
                                            onPressed: () async {
                                              final v = await scanCameraCode();
                                              if (mounted && v != null) {
                                                search.text = v;
                                                scan(v);
                                              }
                                            },
                                          )
                                        : null,
                                  ),
                                ),
                                if (saving) const LinearProgressIndicator(),
                                if (list.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Text('Мөр олдсонгүй'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        SliverList.builder(
                          itemCount: list.length,
                          itemBuilder: (ctx, i) {
                            final r = list[i];
                            final subtitle = [
                              if (r['branch'] is String) r['branch'],
                              r['warehouse'],
                              r['sku'],
                              r['batch_number'],
                              if (log && _invoiceNumber(r).isNotEmpty)
                                'Нэхэмжлэх № ${_invoiceNumber(r)}',
                              if (r['expiration_date'] != null &&
                                  !r['expiration_date'].toString().startsWith(
                                    '0001',
                                  ))
                                _displayApiDate(r['expiration_date']),
                            ].where((v) => v != null && v != '').join(' · ');
                            if (log)
                              return ListTile(
                                title: Text(
                                  "${r['product']} · ${r['source'] ?? '—'} → ${r['destination'] ?? '—'} · ${r['quantity']}",
                                ),
                                subtitle: Text(
                                  "$subtitle · ${_displayApiDate(r['created_at'])} · ${r['kind'] == 'count'
                                      ? 'Тооллого · бүртгэлд ${r['expected']}'
                                      : r['kind'] == 'out'
                                      ? 'Хасалт'
                                      : 'Шилжилт'}",
                                ),
                              );
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          "${r['code'] ?? 'Оноогоогүй'}  ·  ${r['qty']} ш",
                                          style: const TextStyle(
                                            color: green,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          "${r['product']}",
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (_invoiceNumber(r).isNotEmpty)
                                          Text(
                                            'Нэхэмжлэх № ${_invoiceNumber(r)}',
                                            style: const TextStyle(
                                              color: _accent,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        if (subtitle.isNotEmpty)
                                          Text(
                                            subtitle,
                                            style: const TextStyle(
                                              color: _subtle,
                                            ),
                                          ),
                                      ],
                                    ),
                                    Wrap(
                                      children: [
                                        if (r['location_id'] != null &&
                                            _countId(r['stock_id']).isNotEmpty)
                                          TextButton(
                                            onPressed: () => action(r, true),
                                            child: const Text('Тоолох'),
                                          ),
                                        if ((_amount(r['qty']) ?? 0) > 0 &&
                                            _countId(r['stock_id']).isNotEmpty)
                                          OutlinedButton(
                                            onPressed: () => action(r, false),
                                            child: const Text('Шилжүүлэх'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// Quantities use the ledger's three decimal places, including split lines.
List<_ShelfRow> shelfPickPlan(List<_ShelfRow> rows, List<_ShelfRow> items) {
  int units(dynamic q) => (num.parse('$q') * 1000).round();
  String expiry(_ShelfRow r) {
    final d = r['expiration_date']?.toString() ?? '';
    return d.isEmpty || d.startsWith('0001') ? '9999' : d;
  }

  final stock = [
    for (final r in rows)
      if (units(r['qty']) > 0) {...r, 'left': units(r['qty'])},
  ]..sort((a, b) => (a['pick_rank'] as int).compareTo(b['pick_rank']));
  final plan = <_ShelfRow>[];
  for (final item in items) {
    var need = units(item['quantity']);
    final eligible = stock
        .where(
          (r) =>
              r['variant_id'] == item['variant_id'] &&
              r['warehouse_id'] == item['warehouse_id'] &&
              r['left'] > 0,
        )
        .toList();
    if (eligible.isNotEmpty) {
      final first = eligible.reduce(
        (a, b) => expiry(a).compareTo(expiry(b)) <= 0 ? a : b,
      );
      for (final r in eligible) {
        if (need <= 0) break;
        final take = math.min(need, r['left'] as int);
        plan.add({
          ...r,
          'take': take / 1000,
          if (expiry(first).compareTo(expiry(r)) < 0)
            'warning':
                "Түрүүлж дуусах лот · ${first['batch_number']} · ${first['code'] ?? 'Оноогоогүй'}",
        });
        r['left'] -= take;
        need -= take;
      }
    }
    if (need > 0)
      plan.add({
        'missing': true,
        'warehouse': item['warehouse_name'],
        'product': item['product_name'],
        'take': need / 1000,
        'code': 'Дутуу',
      });
  }
  return plan..sort(
    (a, b) => "${a['warehouse']} ${a['code']}".compareTo(
      "${b['warehouse']} ${b['code']}",
    ),
  );
}
