part of '../main.dart';

const _sites = ['Oyudent', 'Centech'];

List<Map<String, dynamic>> _branchRefs(Object? data) {
  final refs = <String, Map<String, dynamic>>{};
  for (final row in _asMapList(data)) {
    final id = (row['id'] ?? row['branch_id'] ?? '').toString().trim();
    if (id.isNotEmpty)
      refs[id] = {
        ...row,
        'id': id,
        'name': row['name'] ?? row['branch_name'] ?? row['company_name'] ?? id,
      };
  }
  return refs.values.toList();
}

String? _companyLabel(Object? value) {
  final words =
      value?.toString().toLowerCase().split(RegExp(r'[^a-zа-яёөү0-9]+')) ?? [];
  if (words.any(const {'oyudent', 'оюудент', 'оюдент'}.contains))
    return _sites.first;
  if (words.any(
    const {
      'centech',
      'сэнтех',
      'сентех',
      'центех',
      'сентек',
      'сэнтек',
      'центеч',
    }.contains,
  ))
    return _sites.last;
  return null;
}

String? _siteName(Map row) =>
    _companyLabel(row['name']) ??
    _companyLabel(row['branch_name']) ??
    _companyLabel(row['company_name']) ??
    _companyLabel(row['code']);

class _Balance {
  _Balance(this.first);
  final _StockLine first;
  final stock = <String, List<_StockLine>>{};
  num total(String site) =>
      (stock[site] ?? []).fold<num>(0, (sum, l) => sum + l.qty);
  String get detail => [
    first.product.reference,
    first.variant,
  ].where((s) => s.isNotEmpty).join(' · ');
  late final search = stock.values
      .expand((rows) => rows)
      .map((l) => l.search)
      .join(' ');
}

// Match variants by IDs, falling back to the SKU and explicit attributes.
List<_Balance> _balances(Map<String, List<_StockLine>> stock) {
  final grouped = <Object, _Balance>{};
  for (final entry in stock.entries) {
    for (final line in entry.value) {
      final row = line.product.apiStock!;
      final id = row['product_id']?.toString() ?? '';
      final variant = (row['variant_id'] ?? row['product_variant_id'] ?? '')
          .toString();
      final sku = line.product.reference.trim();
      final Object key = id.isEmpty && sku.isEmpty && variant.isEmpty
          ? line
          : (
              id,
              variant,
              variant.isEmpty ? sku : '',
              variant.isEmpty ? line.variant : '',
            );
      final item = grouped.putIfAbsent(key, () => _Balance(line));
      (item.stock[entry.key] ??= []).add(line);
    }
  }
  return grouped.values.toList()
    ..sort((a, b) => a.first.product.name.compareTo(b.first.product.name));
}

class _BranchOverview extends StatefulWidget {
  const _BranchOverview({
    required this.api,
    this.branches = const [],
    this.catalog = const [],
  });
  final OyudentApi api;
  final List<Map<String, dynamic>> branches, catalog;

  @override
  State<_BranchOverview> createState() => _BranchOverviewState();
}

class _BranchOverviewState extends State<_BranchOverview> {
  final search = TextEditingController();
  final stock = <String, List<_StockLine>>{};
  final warnings = <String, String>{};
  final locations = <({String site, String name, int rows})>[];
  List<_Balance> balances = [];
  final transfers =
      <
        Object,
        ({String direction, String title, String date, List<_Row> lines})
      >{};
  final values = <String, Future<_Valuation>>{};
  bool loading = true, loadingTransfers = false, transferLoaded = false;
  String? transferError;
  int page = 0;

  late final branchSites = <String, String>{
    for (final b in widget.branches)
      if (_siteName(b) != null) b['id'].toString(): _siteName(b)!,
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> loadSite(
    String site,
    Map<String, Map<String, dynamic>> catalog,
  ) async {
    final ids = branchSites.entries
        .where((e) => e.value == site)
        .map((e) => e.key)
        .toList();
    if (ids.isEmpty) {
      warnings[site] = '$site · Эрхтэй салбарын жагсаалтад олдсонгүй.';
      return;
    }
    try {
      final rows = await Future.wait(
        ids.map((id) => _incomingStocks(widget.api, id, refs: widget.branches)),
      );
      values[site] =
          Future.wait([
            for (int i = 0; i < ids.length; i++)
              _stockValue(widget.api, ids[i], rows[i], refs: widget.branches),
          ]).then((parts) {
            final total = _Valuation();
            for (final part in parts) {
              total.combine(part);
            }
            return total;
          });
      stock[site] = [
        for (final r in rows.expand((rows) => rows))
          _StockLine(
            Product.fromApi({
              if (catalog[r['product_id']?.toString()] case final meta?)
                if (_matchesBranch(
                  meta,
                  r['branch_id'].toString(),
                  refs: widget.branches,
                  allowUnscoped: true,
                ))
                  ...meta,
              ...r,
            }),
          ),
      ];
    } catch (_) {
      warnings[site] = '$site · Үлдэгдэл татаж чадсангүй.';
    }
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      warnings.clear();
      stock.clear();
      values.clear();
      locations.clear();
    });
    var refs = <Map<String, dynamic>>[];
    final catalog = {
      for (final p in widget.catalog)
        if (p['id'] != null) p['id'].toString(): p,
    };
    await Future.wait([
      for (final site in _sites) loadSite(site, catalog),
      () async {
        try {
          refs = _asMapList(await widget.api.get('/warehouse/ref/list'));
        } catch (_) {
          warnings['locations'] = 'Байршлын лавлахыг татаж чадсангүй. Зөвхөн үлдэгдэлтэй байршлыг харуулж байна.';
        }
      }(),
    ]);
    if (!mounted) return;
    for (final site in _sites) {
      final places = <String, String>{};
      final counts = <String, int>{};
      for (final l in stock[site] ?? <_StockLine>[]) {
        final id = (l.product.apiStock?['warehouse_id'] ?? '').toString();
        final key = id.isEmpty ? 'name:${l.place}' : id;
        places[key] = l.place.isEmpty ? 'Байршил тодорхойгүй' : l.place;
        counts.update(key, (n) => n + 1, ifAbsent: () => 1);
      }
      for (final r in refs) {
        final id = (r['id'] ?? r['warehouse_id'] ?? '').toString();
        if (id.isEmpty) continue;
        final visible = branchSites.entries.any(
          (b) =>
              b.value == site &&
              _matchesBranch(
                r,
                b.key,
                refs: widget.branches,
                allowUnscoped: places.containsKey(id),
              ),
        );
        if (!visible) continue;
        final name = (r['name'] ?? r['warehouse_name'] ?? '').toString().trim();
        if (name.isNotEmpty) places[id] = name;
      }
      for (final p in places.entries) {
        locations.add((site: site, name: p.value, rows: counts[p.key] ?? 0));
      }
    }
    balances = _balances(stock);
    setState(() => loading = false);
  }

  Future<void> loadTransfers() async {
    if (loadingTransfers) return;
    setState(() {
      loadingTransfers = true;
      transferError = null;
      transfers.clear();
    });
    try {
      if (!_sites.every(branchSites.containsValue)) {
        throw const FormatException('Хоёр салбарын эрх шаардлагатай.');
      }
      final rows = _asMapList(
        await widget.api.get('/order/internal-transfer/list?no_paginate=1'),
      );
      if (!mounted) return;
      for (final r in rows) {
        final label = (r['direction_label'] ?? '').toString();
        final fromId =
            r['source_branch_id'] ?? r['from_branch_id'] ?? r['branch_id'];
        final toId =
            r['destination_branch_id'] ??
            r['to_branch_id'] ??
            r['receiving_branch_id'];
        final from =
            branchSites[fromId?.toString()] ??
            _companyLabel(
              r['source_branch_name'] ??
                  r['from_branch_name'] ??
                  r['branch_name'],
            );
        final to =
            branchSites[toId?.toString()] ??
            _companyLabel(
              r['destination_branch_name'] ??
                  r['to_branch_name'] ??
                  r['receiving_branch_name'] ??
                  r['company_name'],
            );
        final named = label
            .split(RegExp(r'[^a-zA-Zа-яА-ЯёЁөүӨҮ0-9]+'))
            .map(_companyLabel)
            .whereType<String>()
            .toSet();
        if (fromId != null && !branchSites.containsKey(fromId.toString()))
          continue;
        if (toId != null && !branchSites.containsKey(toId.toString())) continue;
        final direction = from != null && to != null
            ? (from == to ? '' : '$from → $to')
            : named.length == 2
            ? label
            : '';
        if (direction.isEmpty) continue;
        final date = _invoiceDate(r);
        final ref = _invoiceNumber(r);
        final id =
            r['order_id'] ??
            r['orderId'] ??
            r['out_invoice_id'] ??
            r['outInvoiceId'] ??
            r['invoice_id'] ??
            r['invoiceId'];
        final key = (
          direction,
          fromId,
          toId,
          id ?? (ref.isEmpty ? r : (ref, date)),
        );
        final invoice = transfers.putIfAbsent(
          key,
          () => (
            direction: direction,
            title: _invoiceTitle(r),
            date: date,
            lines: <_Row>[],
          ),
        );
        invoice.lines.add(r);
        if (invoice.title == _noInvoiceNumber && ref.isNotEmpty) {
          transfers[key] = (
            direction: invoice.direction,
            title: ref,
            date: invoice.date,
            lines: invoice.lines,
          );
        }
      }
      transferLoaded = true;
    } catch (e) {
      transferError = e is FormatException
          ? e.message
          : 'Шилжүүлгийн жагсаалтыг татаж чадсангүй.';
    } finally {
      if (mounted) setState(() => loadingTransfers = false);
    }
  }

  Widget number(String text, {bool header = false}) => SizedBox(
    width: MediaQuery.sizeOf(context).width < 420 ? 68 : 98,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(
        text,
        style: TextStyle(
          fontSize: header ? 13 : 16,
          fontWeight: FontWeight.w700,
          color: header ? _subtle : _navy,
        ),
      ),
    ),
  );
  Widget item(_Balance b) => ExpansionTile(
    tilePadding: const EdgeInsets.symmetric(horizontal: 12),
    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    title: Text(
      b.first.product.name,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
    subtitle: b.detail.isEmpty
        ? null
        : Text(b.detail, style: const TextStyle(fontSize: 12, color: _subtle)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final site in _sites)
          number(stock.containsKey(site) ? _stockText(b.total(site)) : '—'),
      ],
    ),
    children: [
      for (final group in b.stock.entries)
        for (final line in group.value)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(group.key),
            subtitle: Text(
              [
                line.place,
                line.lot,
                line.expiry,
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
            trailing: Text('${_stockText(line.qty)} ш'),
          ),
    ],
  );

  Widget results() {
    final terms = _searchTerms(search.text);
    bool matches(String text) => terms.every(text.toLowerCase().contains);
    final items = balances
        .where((b) => terms.every(b.search.contains))
        .toList();
    final places = locations
        .where((l) => matches('${l.site} ${l.name}'))
        .toList();
    final moves = transfers.values
        .where(
          (t) => matches(
            _joinFields([
              t.direction,
              t.title,
              t.date,
              for (final r in t.lines) ...[
                _stockCaption(r),
                _stockLot(r),
                r['warehouse_name'],
              ],
            ]),
          ),
        )
        .toList();
    final n = [items.length, places.length, moves.length][page];
    if (page == 2 && transferError != null)
      return Center(child: Text(transferError!, textAlign: TextAlign.center));
    if (n == 0)
      return Center(
        child: Text(
          page == 2
              ? 'Хоёр салбарын хооронд тохирох шилжүүлэг олдсонгүй.'
              : 'Тохирох мэдээлэл олдсонгүй.',
          textAlign: TextAlign.center,
        ),
      );
    return ListView.separated(
      key: ValueKey((page, search.text)),
      itemCount: n,
      separatorBuilder: (_, i) => const Divider(height: 1),
      itemBuilder: (_, i) {
        if (page == 0) return item(items[i]);
        if (page == 1) {
          final p = places[i];
          return ListTile(
            leading: const Icon(Icons.warehouse_outlined, color: _accent),
            title: Text(p.name),
            subtitle: Text(p.site),
            trailing: Text(stock.containsKey(p.site) ? '${p.rows} мөр' : '—'),
          );
        }
        final t = moves[i];
        final info = _joinFields([
          t.direction,
          t.date,
          '${t.lines.length} мөр',
        ]);
        final amounts = t.lines
            .map((r) => _amount(r['gross_line_after'] ?? r['gross_line_total']))
            .whereType<num>()
            .toList();
        return ListTile(
          leading: const Icon(Icons.receipt_long_outlined, color: _accent),
          title: Text(t.title),
          subtitle: Text(
            _joinFields([
              info,
              if (amounts.length == t.lines.length)
                _mnt(amounts.reduce((a, b) => a + b)),
            ]),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => _InvoiceProducts(
                title: t.title,
                info: _joinFields([t.direction, t.date]),
                load: () async => t.lines,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final waiting = page == 2 ? loadingTransfers : loading;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'Oyudent ↔ Centech',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
          actions: [
            const _DataLabel(),
            IconButton(
              tooltip: 'Шинэчлэх',
              onPressed: waiting
                  ? null
                  : page == 2
                  ? loadTransfers
                  : load,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: TabBar(
            labelPadding: EdgeInsets.zero,
            onTap: (index) {
              setState(() {
                page = index;
                search.clear();
              });
              if (index == 2 && !transferLoaded) loadTransfers();
            },
            tabs: const [
              Tab(text: 'Үлдэгдэл'),
              Tab(text: 'Агуулах'),
              Tab(text: 'Шилжүүлэг'),
            ],
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    if (page == 0 &&
                        !waiting &&
                        MediaQuery.viewInsetsOf(context).bottom == 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            for (final site in _sites)
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _railColor,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  padding: const EdgeInsets.all(12),
                                  child: FutureBuilder<_Valuation>(
                                    key: ObjectKey(values[site] ?? site),
                                    future: values[site],
                                    builder: (_, snap) {
                                      final v = snap.data;
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            site,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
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
                                              v?.value ??
                                                  (values.containsKey(site)
                                                      ? '…'
                                                      : 'Мэдээлэлгүй'),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          if (v != null && v.missing > 0)
                                            Text(
                                              '${v.missing} мөр дутуу',
                                              style: const TextStyle(
                                                color: Color(0xffffdc90),
                                                fontSize: 12,
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: [
                          'Нэр, SKU, баркод, лот',
                          'Салбар, агуулах',
                          'Бараа, баримт, чиглэл',
                        ][page],
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Хайлт арилгах',
                                onPressed: () => setState(search.clear),
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
                    if (!waiting && page != 2)
                      for (final warning in warnings.entries)
                        if (warning.key != 'locations' || page == 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              warning.value,
                              style: const TextStyle(color: warningInk),
                            ),
                          ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Material(
                        color: Colors.white,
                        shape: _panelShape,
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            if (page == 0)
                              Container(
                                color: inputSurface,
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Бараа / SKU',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                          color: _subtle,
                                        ),
                                      ),
                                    ),
                                    for (final site in _sites)
                                      number(site, header: true),
                                  ],
                                ),
                              ),
                            Expanded(
                              child: waiting
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : results(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
