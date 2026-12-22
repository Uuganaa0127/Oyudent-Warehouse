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
      'сентеч',
      'сэнтеч',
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

class _TransferInvoice {
  _TransferInvoice(this.from, this.to, this.direction, this.orderId, this.date);
  final String? from, to, orderId;
  final String direction, date;
  final numbers = <String>{};
  final receipts = <String>{};
  final receiptIds = <String>{};
  bool get canLoad =>
      (orderId != null && from != null) ||
      (to != null && receiptIds.length == 1);
  final lines = <_Row>[];
  final amounts = <num>{};
  String get title => numbers.singleOrNull ?? _noInvoiceNumber;
  String get subtitle => _joinFields([
    direction,
    date,
    if (receipts.length == 1 && receipts.single != title)
      'Орлого № ${receipts.single}',
  ]);
  num? get amount =>
      amounts.singleOrNull ?? _completeSum(lines.map(_transferGross));
  String get search => _joinFields([title, subtitle]).toLowerCase();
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
    'sourceBranchId',
    'from_branch_id',
    'fromBranchId',
    'branch_id',
    'branchId',
  ]);
  final toIds = read([
    'destination_branch_id',
    'destinationBranchId',
    'to_branch_id',
    'toBranchId',
    'receiving_branch_id',
    'receivingBranchId',
  ]);
  if (fromIds.length > 1 ||
      toIds.length > 1 ||
      [...fromIds, ...toIds].any((id) => !sites.containsKey(id)))
    return null;
  final fromNames = read([
    'source_branch_name',
    'sourceBranchName',
    'from_branch_name',
    'branch_name',
    'branchName',
  ]);
  final toNames = read([
    'destination_branch_name',
    'destinationBranchName',
    'to_branch_name',
    'receiving_branch_name',
    'receivingBranchName',
  ]);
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
  final label = (row['direction_label'] ?? row['directionLabel'] ?? '')
      .toString();
  if (!orderHeader && !label.contains('↔')) {
    final names = label
        .split(RegExp(r'[^a-zA-Zа-яА-ЯёЁөүӨҮ0-9]+'))
        .map(_companyLabel)
        .whereType<String>()
        .toList();
    if (names.length == 2) {
      final reverse = label.contains('←') || label.contains('<-');
      from.add(reverse ? names.last : names.first);
      to.add(reverse ? names.first : names.last);
    }
  }
  if (to.isEmpty) {
    final buyer = _linkedId([row['company_id'], row['companyId']]);
    final name = (row['company_name'] ?? row['companyName'] ?? '')
        .toString()
        .toLowerCase()
        .trim();
    final matches = refs.where((b) {
      final company = _linkedId([b['company_id'], b['companyId']]);
      if (buyer != null && company != null) return buyer == company;
      return name.isNotEmpty &&
          name == b['name']?.toString().toLowerCase().trim();
    }).toList();
    if (matches.length == 1 &&
        sites.containsKey(matches.single['id'].toString())) {
      final id = matches.single['id'].toString();
      toIds.add(id);
      to.add(sites[id]!);
    } else if (!orderHeader &&
        buyer == null &&
        matches.isEmpty &&
        _companyLabel(name) != null) {
      to.add(_companyLabel(name)!);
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
  final transfers = <Object, _TransferInvoice>{};
  bool showProducts = false;
  String? direction;
  final values = <String, Future<_Valuation>>{};
  bool loading = true, loadingTransfers = false, transferLoaded = false;
  String? transferError, transferWarning;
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

  void addTransfer(_Row row, {bool orderHeader = false}) {
    final route = _transferRoute(
      row,
      branchSites,
      widget.branches,
      orderHeader: orderHeader,
    );
    if (route == null) return;
    final nested = row['order'];
    final order = nested is Map ? Map<String, dynamic>.from(nested) : null;
    final ids = {
      for (final value in [
        row['order_id'],
        row['orderId'],
        row['out_invoice_id'],
        row['outInvoiceId'],
        order?['id'],
        if (orderHeader) row['id'],
      ])
        if (_linkedId([value]) case final id?) id,
    };
    if (ids.length > 1) return;
    final id = ids.singleOrNull;
    final incoming = _linkedId([
      row['receiving_invoice_id'],
      row['incoming_invoice_id'],
      row['transfer_in_invoice_id'],
      row['receivingInvoiceId'],
      row['incomingInvoiceId'],
    ]);
    final out = _invoiceNumber({
      'invoice_number':
          row['out_invoice_number'] ??
          row['outInvoiceNumber'] ??
          row['order_invoice_number'],
    });
    final ref = out.isNotEmpty ? out : _invoiceNumber(row, header: true);
    final date = _invoiceDate({...?order, ...row});
    final direction = '${route.from} → ${route.to}';
    final key = (
      direction,
      route.fromId,
      route.toId,
      id ??
          (incoming != null
              ? ('receipt', incoming)
              : (ref.isEmpty ? row : ('ref', ref, date))),
    );
    final invoice = transfers.putIfAbsent(
      key,
      () => _TransferInvoice(route.fromId, route.toId, direction, id, date),
    );
    if (incoming != null) invoice.receiptIds.add(incoming);
    if (ref.isNotEmpty) invoice.numbers.add(ref);
    final receipt = _linkedId([
      row['receiving_invoice_number'],
      row['incoming_invoice_number'],
      row['in_invoice_number'],
      row['receivingInvoiceNumber'],
      row['inInvoiceNumber'],
    ]);
    if (receipt != null) invoice.receipts.add(receipt);
    final amount = _amount(
      row['total_gross_amount'] ??
          row['gross_amount_after'] ??
          order?['total_gross_amount'],
    );
    if (amount != null) invoice.amounts.add(amount);
    final embedded =
        row['items'] ?? row['lines'] ?? row['products'] ?? order?['items'];
    final entries = embedded is List ? _asMapList(embedded) : [row];
    for (final item in entries) {
      if (embedded is List) {
        if (route.fromId == null ||
            !_matchesBranch(
              item,
              route.fromId!,
              refs: widget.branches,
              allowUnscoped: true,
            ))
          continue;
        if (id != null &&
            !_lineBelongsToInvoice(
              item,
              route.fromId!,
              id,
              outgoing: true,
              refs: widget.branches,
            ))
          continue;
        final target = _linkedId([
          item['destination_branch_id'],
          item['to_branch_id'],
          item['receiving_branch_id'],
        ]);
        if (target != null && target != route.toId) continue;
      }
      if (_transferProduct(item) case final product?)
        invoice.lines.add(product);
    }
  }

  Future<void> hydrate(_TransferInvoice transfer) async {
    if (transfer.lines.isNotEmpty || !transfer.canLoad) return;
    if (transfer.orderId != null && transfer.from != null)
      await loadOrder(transfer);
    final receipt = transfer.receiptIds.singleOrNull;
    final branch = transfer.to;
    if (transfer.lines.isNotEmpty || receipt == null || branch == null) return;
    try {
      // Only a receiving invoice explicitly linked to this transfer qualifies.
      final lines = await _invoiceLines(
        widget.api,
        branch,
        receipt,
        refs: widget.branches,
      );
      for (final line in lines) {
        final source = _linkedId([
          line['source_order_id'],
          line['out_order_id'],
        ]);
        if (source != null &&
            transfer.orderId != null &&
            source != transfer.orderId)
          continue;
        final number = _invoiceNumber(line);
        if (number.isNotEmpty) transfer.receipts.add(number);
        if (_transferProduct({
              ...line,
              'quantity': line['first_quantity'] ?? line['quantity'],
            })
            case final product?)
          transfer.lines.add(product);
      }
    } on Exception {
      // Unknown products and quantities stay unavailable.
    }
  }

  Future<void> loadOrder(_TransferInvoice transfer) async {
    try {
      final order = await _orderAtBranch(
        widget.api,
        transfer.from!,
        transfer.orderId!,
        refs: widget.branches,
      );
      final target = _linkedId([
        order['receiving_branch_id'],
        order['destination_branch_id'],
        order['to_branch_id'],
        order['receivingBranchId'],
      ]);
      if (target != null && target != transfer.to) return;
      final number = _invoiceNumber(order, header: true);
      if (number.isNotEmpty &&
          transfer.numbers.isNotEmpty &&
          !transfer.numbers.contains(number))
        return;
      addTransfer({
        ...order,
        'order_id': transfer.orderId,
        'source_branch_id': transfer.from,
        'destination_branch_id': transfer.to,
        'direction_label': transfer.direction,
      });
    } on Exception {
      // Keep the confirmed invoice visible even without detail permissions.
    }
  }

  Future<void> loadTransfers() async {
    if (loadingTransfers) return;
    setState(() {
      loadingTransfers = true;
      transferError = null;
      transferWarning = null;
      transferLoaded = false;
      transfers.clear();
    });
    try {
      if (!_sites.every(branchSites.containsValue))
        throw const FormatException('Хоёр салбарын эрх шаардлагатай.');
      var reportAvailable = false;
      try {
        final rows = _asMapList(
          await widget.api.get('/order/internal-transfer/list?no_paginate=1'),
        );
        if (!mounted) return;
        for (final row in rows) {
          addTransfer(row);
        }
        reportAvailable = true;
      } on Exception {
        // Older installations expose shipped orders without a transfer report.
      }
      if (transfers.isEmpty) {
        var failed = false;
        for (final source in branchSites.keys) {
          if (!mounted) return;
          try {
            final orders = await _branchDocuments(
              widget.api,
              source,
              widget.branches,
              outgoing: true,
            );
            for (final row in orders) {
              final status = row['status_code'] ?? row['statusCode'];
              if (status != 'ORDER_STATUS_DELIVERED' &&
                  status != 'ORDER_STATUS_SHIPPING')
                continue;
              addTransfer(row, orderHeader: true);
            }
          } on Exception {
            failed = true;
          }
        }
        if (failed && !reportAvailable && transfers.isEmpty)
          throw const FormatException(
            'Шилжүүлгийн жагсаалтыг татаж чадсангүй.',
          );
        if (failed && transfers.isNotEmpty)
          transferWarning =
              'Зарим салбарын мэдээлэл ирээгүй тул дүн дутуу байна.';
        else if (!reportAvailable)
          transferWarning = 'Шилжүүлгийн тайлан ирээгүй тул салбар хоорондын зарлагыг харуулав.';
      }
      final pending = transfers.values
          .where((t) => t.lines.isEmpty && t.canLoad)
          .toList();
      for (var i = 0; mounted && i < pending.length; i += 4) {
        await Future.wait(pending.skip(i).take(4).map(hydrate));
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

  void choose(int index, {bool products = false}) {
    setState(() {
      page = index;
      search.clear();
      showProducts = products;
      direction = null;
    });
    if (index == 2 && !transferLoaded) loadTransfers();
  }

  Widget transferTabs({bool shortcuts = false}) => Builder(
    builder: (ctx) {
      Widget action(String label, IconData icon, bool products) {
        final active = !shortcuts && showProducts == products;
        return Expanded(
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: active ? green : ink,
              backgroundColor: active ? activeSurface : deepSpaceMid,
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () {
              if (shortcuts) {
                DefaultTabController.of(ctx).animateTo(2);
                choose(2, products: products);
              } else {
                setState(() => showProducts = products);
              }
            },
            icon: Icon(icon, size: 18),
            label: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        );
      }

      return Row(
        children: [
          action('Нэхэмжлэх', Icons.receipt_long_outlined, false),
          const SizedBox(width: 6),
          action('Бараа', Icons.inventory_2_outlined, true),
          if (!shortcuts) ...[
            const SizedBox(width: 6),
            PopupMenuButton<String>(
              tooltip: 'Шилжүүлгийн чиглэл',
              icon: Icon(
                Icons.filter_list_rounded,
                color: direction == null ? muted : green,
              ),
              initialValue: direction ?? '',
              onSelected: (v) =>
                  setState(() => direction = v.isEmpty ? null : v),
              itemBuilder: (_) => [
                const PopupMenuItem(value: '', child: Text('Хоёр чиглэл')),
                for (final d in ['Oyudent → Centech', 'Centech → Oyudent'])
                  PopupMenuItem(value: d, child: Text(d)),
              ],
            ),
          ],
        ],
      );
    },
  );

  void openTransfer(_TransferInvoice t) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _InvoiceProducts(
          title: t.title,
          info: t.subtitle,
          load: () async {
            if (t.lines.isEmpty) {
              await hydrate(t);
              if (mounted) setState(() {});
            }
            return t.lines;
          },
        ),
      ),
    );
  }

  Widget transferResults() {
    if (transferError != null)
      return Center(child: Text(transferError!, textAlign: TextAlign.center));
    final terms = _searchTerms(search.text);
    bool matches(String s) => terms.every(s.toLowerCase().contains);
    String describe(_Row r) => _joinFields([
      _stockCaption(r),
      _transferLot(r),
      r['barcode'],
      r['product_code'],
      r['warehouse_name'],
    ]);
    final invoices = <_TransferInvoice>[];
    final lines = <(_TransferInvoice, _Row)>[];
    var incomplete = 0;
    for (final t in transfers.values) {
      if (direction != null && t.direction != direction) continue;
      if (terms.isNotEmpty &&
          !matches(_joinFields([t.search, ...t.lines.map(describe)])))
        continue;
      if (t.lines.isEmpty) incomplete++;
      invoices.add(t);
      for (final r in t.lines) {
        if (!showProducts ||
            terms.isEmpty ||
            matches('${t.search} ${describe(r)}'))
          lines.add((t, r));
      }
    }
    final n = showProducts ? lines.length : invoices.length;
    final missing = showProducts
        ? incomplete > 0
        : invoices.any((t) => t.lines.isEmpty);
    final qty = missing
        ? null
        : _completeSum(lines.map((e) => _amount(e.$2['quantity'])));
    final amount = showProducts
        ? _completeSum(lines.map((e) => _transferGross(e.$2)))
        : _completeSum(invoices.map((t) => t.amount));
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: inputSurface,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _joinFields([
                  direction,
                  '${showProducts ? lines.map((e) => e.$1).toSet().length : invoices.length} нэхэмжлэх',
                  '${lines.length} мөр',
                  if (qty != null) '${_stockText(qty)} ш',
                  if (amount != null) _mnt(amount),
                ]),
                style: const TextStyle(
                  color: aquaGlow,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (transferWarning != null)
                Text(
                  transferWarning!,
                  style: const TextStyle(color: warningInk, fontSize: 12),
                ),
              if (incomplete > 0)
                Text(
                  '$incomplete нэхэмжлэхийн барааны мэдээлэл дутуу.',
                  style: const TextStyle(color: warningInk, fontSize: 12),
                ),
            ],
          ),
        ),
        Expanded(
          child: n == 0
              ? const Center(
                  child: Text(
                    'Хоёр салбарын хооронд тохирох шилжүүлэг олдсонгүй.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.separated(
                  key: ValueKey((showProducts, search.text, direction)),
                  itemCount: n,
                  separatorBuilder: (_, i) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final t = showProducts ? lines[i].$1 : invoices[i];
                    final r = showProducts ? lines[i].$2 : null;
                    final count = r == null
                        ? _completeSum(
                            t.lines.map((l) => _amount(l['quantity'])),
                          )
                        : _amount(r['quantity']);
                    final value = r == null ? t.amount : _transferGross(r);
                    final label = r == null ? t.title : _stockCaption(r);
                    final products = t.lines
                        .map(_stockCaption)
                        .take(2)
                        .join(', ');
                    final caption = r == null
                        ? _joinFields([
                            if (t.lines.isNotEmpty) '${t.lines.length} мөр',
                            products,
                            if (t.lines.length > 2) '…',
                          ])
                        : _joinFields([
                            t.title,
                            if (_transferLot(r).isNotEmpty)
                              'Лот ${_transferLot(r)}',
                            r['warehouse_name'],
                          ]);
                    return InkWell(
                      onTap: () => openTransfer(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 14,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: ink,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    t.subtitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color:
                                          t.direction.startsWith(_sites.first)
                                          ? green
                                          : violet,
                                    ),
                                  ),
                                  if (caption.isNotEmpty)
                                    Text(
                                      caption,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 116),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (value != null)
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _mnt(value),
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: ink,
                                        ),
                                      ),
                                    ),
                                  if (count != null)
                                    Text(
                                      '${_stockText(count)} ш',
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: muted,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget results() {
    if (page == 2) return transferResults();
    final terms = _searchTerms(search.text);
    bool matches(String text) => terms.every(text.toLowerCase().contains);
    final items = balances
        .where((b) => terms.every(b.search.contains))
        .toList();
    final places = locations
        .where((l) => matches('${l.site} ${l.name}'))
        .toList();
    final n = page == 0 ? items.length : places.length;
    if (n == 0) return const Center(child: Text('Тохирох мэдээлэл олдсонгүй.'));
    return ListView.separated(
      key: ValueKey((page, search.text)),
      itemCount: n,
      separatorBuilder: (_, i) => const Divider(height: 1),
      itemBuilder: (_, i) {
        if (page == 0) return item(items[i]);
        final p = places[i];
        return ListTile(
          leading: const Icon(Icons.warehouse_outlined, color: _accent),
          title: Text(p.name),
          subtitle: Text(p.site),
          trailing: Text(stock.containsKey(p.site) ? '${p.rows} мөр' : '—'),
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
            onTap: choose,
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
                                              color: green,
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
                                                color: warningInk,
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
                    if (page == 2 ||
                        page == 0 &&
                            !waiting &&
                            MediaQuery.viewInsetsOf(context).bottom == 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: transferTabs(shortcuts: page == 0),
                      ),
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: [
                          'Нэр, SKU, баркод, лот',
                          'Салбар, агуулах',
                          'Нэхэмжлэх, бараа, лот, баркод',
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
                        color: panelColor,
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
