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
        'name':
            row['name'] ??
            row['branch_name'] ??
            row['branchName'] ??
            row['mn_name'] ??
            row['mnName'] ??
            row['company_name'] ??
            id,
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
    _companyLabel(row['companyName']) ??
    _companyLabel(row['company'] is Map ? row['company']['name'] : null) ??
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
  final transfers = <Object, _TransferInvoice>{};
  int remainingDetails = 0;
  List<_Row> transferRefs = [];
  final sourceCounts = <String, String>{};
  final recoveredOrders = <(String, String)>{};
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

  void addTransfer(
    _Row row, {
    bool orderHeader = false,
    List<_Row> linked = const [],
  }) {
    final route = _transferRoute(row, branchSites, transferRefs);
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
    final incoming = _transferReceiptId(row);
    final ref = _outgoingNumber(row);
    final date = _invoiceDate({...?order, ...row});
    final direction = '${route.from} → ${route.to}';
    final key = (
      direction,
      route.fromId,
      route.toId,
      id ??
          (incoming != null
              ? ('receipt', incoming)
              : (ref.isEmpty
                    ? row
                    : ('ref', ref, date, _transferWarehouse(row)))),
    );
    final invoice = transfers.putIfAbsent(
      key,
      () => _TransferInvoice(route.fromId, route.toId, direction, id, date),
    );
    if (invoice.date.isEmpty) invoice.date = date;
    if (_transferWarehouse(row) case final place?)
      invoice.warehouses.add(place);
    if (incoming != null) invoice.receiptIds.add(incoming);
    if (ref.isNotEmpty) {
      invoice.numbers.add(ref);
      if (orderHeader) invoice.orderNumber = ref;
    }
    for (final doc in linked) {
      final receiptId = _documentId(doc);
      if (receiptId.isEmpty || doc['branch_id'] != route.toId) continue;
      invoice.receiptIds.add(receiptId);
      final number = _receivingNumber(doc);
      if (number.isNotEmpty) invoice.receipts.add(number);
      final embedded = _asMapList(
        doc['items'] ?? doc['lines'] ?? doc['products'],
      );
      if (embedded.isNotEmpty) {
        invoice.receiptPreviews[receiptId] = [
          for (final line in embedded)
            if (_validReceiptLine(line, invoice, receiptId))
              if (_transferProduct(line) case final product?) product,
        ];
      }
    }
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
          order?['total_gross_amount'] ??
          row['total_gross'] ??
          row['total_amount'] ??
          row['totalGrossAmount'],
    );
    if (amount != null) invoice.amounts.add(amount);
    final embedded =
        row['items'] ?? row['lines'] ?? row['products'] ?? order?['items'];
    final entries = embedded is List ? _asMapList(embedded) : [row];
    final items = <_Row>[];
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
        final childRoute = _transferRoute(
          {
            ...item,
            'linked_source_id': route.fromId,
            'linked_branch_id': route.toId,
          },
          branchSites,
          transferRefs,
        );
        if (childRoute != route) continue;
      }
      if (_transferProduct(item) case final product?) {
        if (orderHeader) {
          items.add(product);
        } else {
          invoice.addReportLine(product);
        }
      }
    }
    if (orderHeader) invoice.useOrderLines(items);
  }

  bool _validReceiptLine(
    _Row line,
    _TransferInvoice transfer,
    String receiptId,
  ) {
    final sender = _receiptSourceBranch(line);
    final source = _receiptSourceOrder(line);
    if (_conflictingReceipt(line) ||
        sender != null && sender != transfer.from ||
        source != null &&
            transfer.orderId != null &&
            source != transfer.orderId)
      return false;
    return _lineBelongsToInvoice(
      {'in_invoice_id': receiptId, ..._receiptOwner(line)},
      transfer.to!,
      receiptId,
      outgoing: false,
      refs: widget.branches,
    );
  }

  Future<void> hydrate(_TransferInvoice transfer) async {
    if (!transfer.canLoad) return;
    transfer.checkedDetails = true;
    if (transfer.orderId != null &&
        transfer.from != null &&
        !recoveredOrders.remove((transfer.from!, transfer.orderId!))) {
      await loadOrder(transfer);
    }
    final branch = transfer.to;
    if (!mounted || branch == null || transfer.receiptIds.isEmpty) return;
    final received = <_Row>[];
    for (final receipt in transfer.receiptIds) {
      if (!mounted) return;
      final preview = transfer.receiptPreviews[receipt] ?? const <_Row>[];
      final items = <_Row>[];
      try {
        final lines = await _invoiceLines(
          widget.api,
          branch,
          receipt,
          refs: widget.branches,
          transferFrom: transfer.from,
          transferOrder: transfer.orderId,
          onPartial: () => transfer.partial = true,
        );
        for (final line in lines) {
          final number = _receivingNumber(line);
          if (number.isNotEmpty) transfer.receipts.add(number);
          if (_transferProduct(line) case final product?) items.add(product);
        }
      } on Exception {
        if (transfer.lines.isEmpty && preview.isEmpty) transfer.partial = true;
      }
      received.addAll(_TransferInvoice._mergeLines(items, preview));
    }
    transfer.useReceiptLines(received);
  }

  Future<void> loadOrder(_TransferInvoice transfer) async {
    try {
      final order = await _orderAtBranch(
        widget.api,
        transfer.from!,
        transfer.orderId!,
        refs: widget.branches,
        verifiedHeader: true,
      );
      if (_inactiveTransfer(order)) {
        transfers.removeWhere((_, invoice) => identical(invoice, transfer));
        return;
      }
      final target = _linkedId([
        order['receiving_branch_id'],
        order['destination_branch_id'],
        order['to_branch_id'],
        order['receivingBranchId'],
      ]);
      if (target != null && target != transfer.to) return;
      final number = _outgoingNumber(order);
      if (number.isNotEmpty &&
          transfer.orderNumber != null &&
          transfer.orderNumber != number)
        return;
      addTransfer({
        ...order,
        'order_id': transfer.orderId,
        'linked_source_id': transfer.from,
        'linked_branch_id': transfer.to,
        'direction_label': transfer.direction,
      }, orderHeader: true);
    } on Exception {
      // Keep the confirmed invoice visible even without detail permissions.
    }
  }

  // A receiving record may identify only its source order. If that order
  // was omitted from the list, use its POS detail to verify the sender.
  Future<int> recoverSenders(List<_Row> orders, List<_Row> receipts) async {
    final listed = {
      for (final order in orders) _documentId(order, outgoing: true),
    };
    final missing = {
      for (final row in receipts)
        if (!_inactiveTransfer(row) &&
            !_conflictingReceipt(row) &&
            _receiptSourceBranch(row) == null &&
            _receiptSenderByName(row, branchSites) == null)
          if (_receiptSourceOrder(row) case final id? when !listed.contains(id))
            id,
    }.toList();
    int unavailable = 0;
    Future<void> recover(String id) async {
      try {
        final detail = await widget.api.orderDetails(id);
        final ids = _sourceValues([
          detail['id'],
          detail['order_id'],
          detail['orderId'],
        ]);
        if (ids.length != 1 || ids.single != id) {
          unavailable++;
          return;
        }
        final source = branchSites.keys
            .where((branch) => _atBranch(detail, branch, refs: widget.branches))
            .singleOrNull;
        if (source == null) return;
        orders.add({...detail, 'branch_id': source, 'id': id});
        recoveredOrders.add((source, id));
      } on Exception {
        unavailable++;
      }
    }

    for (var i = 0; mounted && i < missing.length; i += 4) {
      await Future.wait(missing.skip(i).take(4).map(recover));
    }
    return unavailable;
  }

  Future<void> loadTransfers() async {
    if (loadingTransfers) return;
    setState(() {
      loadingTransfers = true;
      transferError = null;
      transferWarning = null;
      transferLoaded = false;
      transfers.clear();
      sourceCounts.clear();
      recoveredOrders.clear();
      remainingDetails = 0;
    });
    try {
      if (!_sites.every(branchSites.containsValue))
        throw const FormatException('Хоёр салбарын эрх шаардлагатай.');
      var reportAvailable = false, partialReport = false;
      var report = <_Row>[], branchInfo = <_Row>[], buyers = <_Row>[];
      final orders = <_Row>[], receipts = <_Row>[];
      // The POS uses the account's combined document list. Fetch it at
      // most once per type if branch pages are interrupted or both empty.
      final interrupted = <(String, bool)>{};
      Future<void> documents(String branch, bool outgoing) async {
        var incomplete = false;
        final docs = <_Row>[];
        try {
          docs.addAll(
            await _branchDocuments(
              widget.api,
              branch,
              widget.branches,
              outgoing: outgoing,
              fillMissing: false,
              comparison: true,
              onPartial: () => incomplete = true,
            ),
          );
        } on Exception {
          incomplete = true;
        }
        if (incomplete) interrupted.add((branch, outgoing));
        (outgoing ? orders : receipts).addAll(docs);
      }

      Future<void> supplement(bool outgoing) async {
        final docs = outgoing ? orders : receipts;
        if (docs.isNotEmpty && !interrupted.any((key) => key.$2 == outgoing))
          return;
        final route = outgoing ? '/order/list' : '/in-invoice/list';
        try {
          final body = await widget.api.get(
            '$route?no_paginate=1&sort=-created_at,-id',
            allowPartial: true,
          );
          if (body['partial'] == true) {
            for (final branch in branchSites.keys) {
              interrupted.add((branch, outgoing));
            }
          }
          final known = {
            for (final doc in docs)
              (
                doc['branch_id'].toString(),
                _documentId(doc, outgoing: outgoing),
              ),
          };
          // The shared list can fill gaps in either direction. Require
          // each row to establish its own branch without an envelope.
          for (final branch in branchSites.keys) {
            if (!_matchesBranch(
              body,
              branch,
              refs: widget.branches,
              allowUnscoped: true,
            ))
              continue;
            final rows = await _branchDocuments(
              widget.api,
              branch,
              widget.branches,
              outgoing: outgoing,
              fillMissing: false,
              comparison: true,
              response: {'data': body['data']},
            );
            for (final row in rows) {
              final id = _documentId(row, outgoing: outgoing);
              if (id.isNotEmpty && known.add((branch, id))) docs.add(row);
            }
          }
        } on Exception {
          // Keep the verified portion of the original list.
        }
      }

      // A nonempty transfer report may contain only one direction or part
      // of an invoice. Check both sides independently on every refresh.
      await Future.wait([
        () async {
          try {
            final data = await widget.api.get(
              '/order/internal-transfer/list?no_paginate=1',
              allowPartial: true,
            );
            partialReport = data['partial'] == true;
            report = _asMapList(data);
            reportAvailable = data['data'] is List;
          } on Exception {
            /* Older servers expose only orders and receipts. */
          }
        }(),
        () async {
          try {
            branchInfo = _branchRefs(
              await widget.api.get('/branch/list?no_paginate=1'),
            );
          } on Exception {
            /* Optional company identity enrichment. */
          }
        }(),
        () async {
          try {
            buyers = _asMapList(await widget.api.get('/company/ref'));
          } on Exception {
            // Exact branch names and direct receipt links remain usable.
          }
        }(),
        for (final id in branchSites.keys) ...[
          documents(id, true),
          documents(id, false),
        ],
      ]);
      if (!mounted) return;
      await Future.wait([supplement(true), supplement(false)]);
      if (!mounted) return;
      final unavailable = await recoverSenders(orders, receipts);
      if (!mounted) return;
      final missing = interrupted.length;
      if (unavailable > 0) sourceCounts['Илгээгч тодорхойгүй'] = '$unavailable';
      for (final branch in branchSites.keys) {
        for (final outgoing in [true, false]) {
          final docs = outgoing ? orders : receipts;
          final count = docs.where((row) => row['branch_id'] == branch).length;
          final name =
              '${branchSites[branch]} · ${outgoing ? 'Зарлага' : 'Орлого'}';
          sourceCounts[name] =
              '$count${interrupted.contains((branch, outgoing)) ? ' · дутуу' : ''}';
        }
      }
      final refs = [
        for (final b in widget.branches)
          {
            // Keep the authorized branch ID and name even if the wider list
            // contains branches that this account cannot access.
            ...?branchInfo
                .where(
                  (r) =>
                      r['id'] == b['id'] &&
                      (_siteName(r) == null || _siteName(r) == _siteName(b)),
                )
                .singleOrNull,
            ...b,
          },
      ];
      sourceCounts['Шилжүүлгийн тайлан'] = !reportAvailable
          ? 'Ирээгүй'
          : '${report.length}${partialReport ? ' · дутуу' : ''}';
      transferRefs = _withTransferBuyers(refs, buyers);
      final sources = _TransferSources(branchSites, transferRefs)
        ..collect(orders, receipts);
      for (final row in orders) {
        if (sources.linkedOrder(row) case final header?) {
          addTransfer(
            header,
            orderHeader: true,
            linked:
                sources.linkedReceipts[(
                  row['branch_id'].toString(),
                  _documentId(row, outgoing: true),
                )] ??
                const [],
          );
        }
      }
      for (final row in receipts) {
        if (sources.receiptOnly(row) case final header?)
          addTransfer(header, linked: [row]);
      }
      for (final row in report) {
        if (sources.report(row) case final item?) addTransfer(item);
      }
      if (!reportAvailable &&
          missing == branchSites.length * 2 &&
          transfers.isEmpty) {
        throw const FormatException('Шилжүүлгийн жагсаалтыг татаж чадсангүй.');
      }
      if (missing > 0 || partialReport || unavailable > 0) {
        transferWarning = 'Зарим салбарын баримт ирээгүй тул жагсаалт дутуу байж болно. Шинэчилж дахин шалгана уу.';
      } else if (!reportAvailable) {
        transferWarning = 'Шилжүүлгийн тайлан ирээгүй тул холбогдсон орлого, зарлагыг харуулав.';
      }
      final pending = transfers.values.where((t) => t.needsDetails).toList();
      if (pending.isNotEmpty) setState(() => remainingDetails = pending.length);
      for (var i = 0; mounted && i < pending.length; i += 4) {
        final batch = pending.skip(i).take(4).toList();
        await Future.wait(batch.map(hydrate));
        if (mounted) setState(() => remainingDetails -= batch.length);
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
              child: Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: direction == null ? inputSurface : activeSurface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: direction == null ? lineColor : green,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.swap_horiz_rounded,
                      color: direction == null ? muted : green,
                    ),
                    if (MediaQuery.sizeOf(ctx).width > 650) ...[
                      const SizedBox(width: 8),
                      Text(
                        direction ?? 'Хоёр чиглэл',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: ink,
                          fontSize: 13,
                        ),
                      ),
                      const Icon(Icons.expand_more, size: 18, color: muted),
                    ],
                  ],
                ),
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
            if (t.lines.isEmpty && !loadingTransfers) {
              await hydrate(t);
              if (mounted) setState(() {});
            }
            return t.lines;
          },
        ),
      ),
    );
  }

  void showSources() {
    final names = sourceCounts.keys.toList()..sort();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ачаалсан баримтууд'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Салбар бүрийн бүх баримтын тоо. Шилжүүлэгт зөвхөн хоёр салбарын хооронд холбогдсон баримт орно.',
              ),
              const SizedBox(height: 12),
              for (final name in names)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('$name · ${sourceCounts[name]}'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Хаах'),
          ),
        ],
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
      r['ref_number'],
      r['refNumber'],
      r['ref'],
      r['variant_name'],
      r['variant_code'],
      r['warehouse_name'],
    ]);
    final invoices = <_TransferInvoice>[];
    final lines = <(_TransferInvoice, _Row)>[];
    var incomplete = 0;
    final sorted = transfers.values.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    for (final t in sorted) {
      if (direction != null && t.direction != direction) continue;
      if (terms.isNotEmpty &&
          !matches(_joinFields([t.search, ...t.lines.map(describe)])))
        continue;
      if (t.lines.isEmpty || t.partial) incomplete++;
      invoices.add(t);
      for (final r in t.lines) {
        if (!showProducts ||
            terms.isEmpty ||
            matches('${t.search} ${describe(r)}'))
          lines.add((t, r));
      }
    }
    final n = showProducts ? lines.length : invoices.length;
    final missing = incomplete > 0;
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
              Row(
                children: [
                  Expanded(
                    child: Text(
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
                  ),
                  IconButton(
                    tooltip: 'Эх сурвалж харах',
                    icon: const Icon(Icons.info_outline, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: showSources,
                  ),
                ],
              ),
              if (transferWarning != null)
                Text(
                  transferWarning!,
                  style: const TextStyle(color: warningInk, fontSize: 12),
                ),
              if (remainingDetails > 0) ...[
                Text(
                  'Барааны мэдээллийг шалгаж байна · $remainingDetails баримт',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                const LinearProgressIndicator(),
              ] else if (incomplete > 0)
                Text(
                  '$incomplete нэхэмжлэхийн барааны мэдээлэл дутуу.',
                  style: const TextStyle(color: warningInk, fontSize: 12),
                ),
            ],
          ),
        ),
        Expanded(
          child: n == 0
              ? Center(
                  child: Text(
                    remainingDetails > 0
                        ? 'Барааны мэдээллийг татаж байна…'
                        : showProducts && incomplete > 0
                        ? 'Нэхэмжлэхийг нээж барааны мэдээллийг дахин татна уу.'
                        : transferWarning != null
                        ? 'Шилжүүлгийн мэдээлэл дутуу байна. Дахин шинэчилнэ үү.'
                        : 'Хоёр салбарын хооронд тохирох шилжүүлэг олдсонгүй.',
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
                      onTap: loadingTransfers && t.lines.isEmpty
                          ? null
                          : () => openTransfer(t),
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
    final waiting = page == 2 ? loadingTransfers && transfers.isEmpty : loading;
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
              onPressed: (page == 2 ? loadingTransfers : loading)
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
                                    color: site == _sites.first
                                        ? activeSurface
                                        : const Color(0xffeceaff),
                                    border: Border.all(color: lineColor),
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
                                              color: ink,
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
                                                color: ink,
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
