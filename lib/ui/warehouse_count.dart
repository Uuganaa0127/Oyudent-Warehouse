part of '../main.dart';

typedef _CountEntry = ({
  _StockLine line,
  int value,
  String expiry,
  DateTime at,
});

// A missing date is allowed. Preserve the precision printed on the package.
String? _countExpiry(String raw) =>
    raw.trim().isEmpty ? '' : _normalizedExpiry(raw);

String _expiryCaption(String expiry) =>
    'Дуусах огноо · ${expiry.isEmpty ? 'Бүртгээгүй' : expiry}';

class _CountBook {
  _CountBook(this.storageKey);
  final String storageKey;
  bool persistent = kIsWeb;
  bool restored = false;
  int invalidated = 0;

  void restore(Map<_StockLine, String> keys) {
    final byId = {for (final e in keys.entries) e.value: e.key};
    invalidated = 0;
    if (!restored && persistent) {
      try {
        final draft = jsonDecode(readCountDraft(storageKey) ?? '{}') as Map;
        for (final entry in draft.entries) {
          final row = byId[entry.key];
          final data = entry.value;
          final expiry = data is Map
              ? _countExpiry('${data['expiration_date'] ?? row?.expiry ?? ''}')
              : null;
          if (row == null ||
              data is! Map ||
              expiry == null ||
              data['expected'] != row.qty ||
              data['value'] is! int ||
              data['value'] < 0 ||
              DateTime.tryParse('${data['at']}') == null) {
            invalidated++;
            continue;
          }
          entries[entry.key] = (
            line: row,
            value: data['value'],
            expiry: expiry,
            at: DateTime.parse(data['at']),
          );
        }
      } catch (_) {
        persistent = false;
      }
    }
    restored = true;
    entries.removeWhere((id, e) {
      if (byId[id]?.qty == e.line.qty) return false;
      invalidated++;
      return true;
    });
    // Reopening the count constructs new line objects for the same stock IDs.
    entries.updateAll(
      (id, e) => (line: byId[id]!, value: e.value, expiry: e.expiry, at: e.at),
    );
    if (invalidated > 0) save();
  }

  void save() {
    if (!persistent) return;
    try {
      saveCountDraft(
        storageKey,
        entries.isEmpty
            ? null
            : jsonEncode({
                for (final e in entries.entries)
                  e.key: {
                    'expected': e.value.line.qty,
                    'value': e.value.value,
                    'expiration_date': e.value.expiry,
                    'at': e.value.at.toIso8601String(),
                  },
              }),
      );
    } catch (_) {
      persistent = false;
    }
  }

  final entries = <String, _CountEntry>{};
  final requests = <_BoxRequest>[];
}

class _SessionBadge extends StatelessWidget {
  const _SessionBadge();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _softGreen,
      borderRadius: BorderRadius.circular(7),
    ),
    child: const Text(
      'Ноорог',
      style: TextStyle(
        color: _accent,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

// The branch stock API only lists lots. Scannable catalogue variants with
// no lot still belong in the physical count, but the counts API requires
// a real stock_id. Keep that ID separate from catalogue and variant IDs.
String _countId(Object? value) {
  final key = _linkedId([value]);
  return key == null || key == '0' ? '' : key;
}

enum _CountFilter {
  all('Бүгд'),
  pending('Тоолоогүй'),
  counted('Тоолсон'),
  local('Зөвхөн CSV');

  const _CountFilter(this.title);
  final String title;
}

class _CountInventory {
  final lines = <_StockLine>[];
  final ids = <_StockLine, Object>{};
  final catalogOnly = <_StockLine>{};

  _CountInventory(_OperationsHub hub) {
    bool allowed(_Row row) => _matchesBranch(
      row,
      hub.branchId,
      refs: hub.branches,
      allowUnscoped: true,
    );
    String productId(_Row c) =>
        _countId(c['product_id'] ?? c['productId'] ?? c['id']);
    String variantId(_Row r) => _countId(
      r['variant_id'] ??
          r['product_variant_id'] ??
          r['variantId'] ??
          r['productVariantId'],
    );
    final products = <String, _Row>{
      for (final c in hub.catalog.where(allowed))
        if (productId(c).isNotEmpty) productId(c): c,
    };
    final variants = {
      for (final e in products.entries)
        e.key: {
          for (final v in receivingVariants(
            e.value['variants'],
            productId: e.key,
          ).where(allowed))
            if (_countId(v['id']).isNotEmpty) _countId(v['id']): v,
        },
    };
    // Never make a sibling variant's barcode match the wrong stock row.
    _Row metadata(String key, String variant) {
      final fields = <String, dynamic>{...?products[key]}
        ..remove('variants')
        ..remove('barCode')
        ..remove('id');
      final v = variants[key]?[variant];
      if (v == null) return fields;
      final details = <String, dynamic>{
        'variant_name': v['variant_name'] ?? v['variantName'] ?? v['name'],
        for (final field in const ['color', 'size', 'unit'])
          '${field}_name':
              v['${field}_name'] ??
              v['${field}Name'] ??
              v[field] ??
              v['${field}Code'] ??
              v['${field}_code'],
        'barcode': v['barcode'] ?? v['barCode'] ?? '',
        if (v['sku'] != null) 'sku': v['sku'],
        'weight': v['weight'],
      };
      if (details.values.every((value) => value == null || value == '')) {
        details['variant_name'] = 'Хувилбар $variant';
      }
      return fields
        ..addAll(details)
        ..['variant_id'] = variant;
    }

    final stocked = <String, Set<String>>{};
    final seenIds = <String, _StockLine>{};
    for (final row in hub.stock) {
      if (!_matchesBranch(row, hub.branchId, refs: hub.branches)) continue;
      final key = _countId(row['product_id'] ?? row['productId']);
      var variant = variantId(row);
      final registered = variants[key];
      if (variant.isEmpty && registered != null) {
        final code = _countId(row['barcode'] ?? row['barCode']);
        final match = code.isEmpty
            ? registered.keys.singleOrNull
            : registered.keys.where((id) {
                final v = registered[id]!;
                return _countId(v['barcode'] ?? v['barCode']) == code;
              }).singleOrNull;
        if (match != null) variant = match;
      }
      final fields = metadata(key, variant);
      final line = _StockLine(
        Product.fromApi({
          ...fields,
          ...row,
          for (final e in fields.entries)
            if (row[e.key] == null || row[e.key] == '') e.key: e.value,
        }),
      );
      lines.add(line);
      (stocked[key] ??= {}).add(variant);
      final id =
          row['stock_id'] ?? row['stockId'] ?? row['stockID'] ?? row['id'];
      final normalized = _countId(id);
      if (id == null || normalized.isEmpty) continue;
      final previous = seenIds[normalized];
      if (previous == null) {
        ids[line] = id;
        seenIds[normalized] = line;
      } else {
        // Ambiguous split balances cannot safely be posted as a full lot.
        ids.remove(previous);
      }
    }
    for (final key in products.keys) {
      final registered = variants[key]!;
      final balances = stocked[key];
      if (balances != null && registered.isEmpty) continue;
      for (final variant in registered.isEmpty ? const [''] : registered.keys) {
        if (balances?.contains(variant) == true) continue;
        final fields = metadata(key, variant);
        final line = _StockLine(
          Product.fromApi({...fields, 'product_id': key, 'quantity': 0}),
        );
        catalogOnly.add(line);
        lines.add(line);
      }
    }
  }
}

class _QuickCount extends StatefulWidget {
  const _QuickCount({
    required this.hub,
    required this.initial,
    required this.missing,
  });
  final _OperationsHub hub;
  final String initial;
  final bool missing;
  @override
  State<_QuickCount> createState() => _QuickCountState();
}

class _QuickCountState extends State<_QuickCount>
    with SingleTickerProviderStateMixin {
  late final tabs = TabController(length: 3, vsync: this);
  late final search = TextEditingController(text: widget.initial);
  final focus = FocusNode();
  _OperationsHub get hub => widget.hub;
  _CountBook get book => hub.book;
  final keys = <_StockLine, String>{};
  late final inventory = _CountInventory(hub);
  List<_StockLine> get lines => inventory.lines;
  late final List<String> shelves;
  String shelf = '';
  _CountFilter filter = _CountFilter.all;
  bool counted(_StockLine line) => book.entries.containsKey(keys[line]);
  bool local(_StockLine line) => !inventory.ids.containsKey(line);
  @override
  void initState() {
    super.initState();
    final occurrences = <String, int>{};
    for (final l in lines) {
      final row = l.product.apiStock;
      final id = jsonEncode([
        row?['product_id'],
        row?['stock_id'] ?? row?['stockId'] ?? row?['stockID'] ?? row?['id'],
        row?['variant_id'] ?? row?['product_variant_id'],
        row?['warehouse_id'],
        row?['in_invoice_id'],
        l.product.name,
        l.product.reference,
        l.variant,
        l.place,
        l.lot,
        l.expiry,
        if (local(l)) ...['local', l.product.barcode],
      ]);
      final n = occurrences.update(id, (n) => n + 1, ifAbsent: () => 1);
      keys[l] = '$id#$n';
    }
    book.restore(keys);
    shelves =
        lines.map((l) => l.address).where((s) => s.isNotEmpty).toSet().toList()
          ..sort();
    if (widget.missing)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) request();
      });
  }

  @override
  void dispose() {
    tabs.dispose();
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> request() async {
    final result = await Navigator.push<_BoxRequest>(
      context,
      MaterialPageRoute(
        builder: (_) => _BoxForm(
          products: hub.products,
          api: hub.api,
          branchId: hub.branchId,
          branch: hub.location,
          worker: hub.userName,
          query: search.text.trim(),
          shelf: shelf,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      book.requests.insert(0, result);
      search.clear();
    });
    tabs.animateTo(2);
  }

  Future<void> count(_StockLine l) async {
    final result = await showDialog<({int value, String expiry, bool next})>(
      context: context,
      builder: (_) => _CountQuantity(
        line: l,
        previous: book.entries[keys[l]],
        local: local(l),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      book.entries[keys[l]!] = (
        line: l,
        value: result.value,
        expiry: result.expiry,
        at: DateTime.now(),
      );
      book.save();
      search.clear();
    });
    if (result.next) {
      if (tabs.index != 0) tabs.animateTo(0);
      focus.requestFocus();
      _notice(context, '${l.product.name} · ${result.value} ш');
    } else {
      tabs.animateTo(1);
    }
  }

  List<_StockLine> matches() {
    final terms = _searchTerms(search.text);
    return lines
        .where(
          (l) =>
              (shelf.isEmpty || l.address == shelf) &&
              switch (filter) {
                _CountFilter.all => true,
                _CountFilter.pending => !counted(l),
                _CountFilter.counted => counted(l),
                _CountFilter.local => local(l),
              } &&
              terms.every(l.search.contains),
        )
        .toList();
  }

  void submit(String value) {
    final results = matches();
    if (value.trim().isNotEmpty && results.length == 1) count(results.single);
  }

  Future<void> scan() async {
    final code = await scanCameraCode();
    if (!mounted || code == null || code.trim().isEmpty) return;
    setState(() => search.text = code.trim());
    submit(search.text);
  }

  Future<void> export() async {
    final csv = StringBuffer('\ufeff');
    void write(List<String> row) =>
        csv.write('${row.map(_csvField).join(",")}\r\n');
    write([
      'Салбар',
      'Ажилтан',
      'Огноо',
      'Бараа',
      'SKU',
      'Баркод',
      'Хувилбар',
      'Лот',
      'Нэхэмжлэхийн дугаар',
      'Системийн дуусах огноо',
      'Тоолсон дуусах огноо',
      'Байршил',
      'Систем',
      'Тоолсон',
      'Зөрүү',
      'Төлөв',
    ]);
    for (final e in book.entries.values) {
      final l = e.line;
      write([
        hub.location,
        hub.userName,
        e.at.toIso8601String(),
        l.product.name,
        l.product.reference,
        l.product.barcode,
        l.variant,
        l.lot,
        _invoiceNumber(l.product.apiStock ?? const {}),
        l.expiry,
        e.expiry,
        l.address,
        _stockText(l.qty),
        '${e.value}',
        _stockText(e.value - l.qty),
        local(l) ? 'Зөвхөн CSV' : 'Үлдэгдэлтэй холбосон',
      ]);
    }
    try {
      await FilePicker.platform.saveFile(
        fileName: _branchCsvName('count', hub.location),
        bytes: Uint8List.fromList(utf8.encode(csv.toString())),
      );
    } catch (_) {
      if (mounted) _notice(context, 'CSV татаж чадсангүй.', failed: true);
    }
  }

  Widget countList() {
    final results = matches();
    final scoped = shelf.isEmpty
        ? lines
        : lines.where((l) => l.address == shelf);
    final progress = scoped.where(counted).length;
    final total = scoped.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: shelf,
                        items: [
                          for (final s in ['', ...shelves])
                            DropdownMenuItem(
                              value: s,
                              child: Text(
                                s.isEmpty ? 'Бүх байршил' : s,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => shelf = v ?? ''),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$progress / $total тоолсон',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _accent,
                    ),
                  ),
                ],
              ),
              LinearProgressIndicator(
                value: total == 0 ? 0 : progress / total,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: search,
                      focusNode: focus,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: submit,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Нэр, баркод, лот, нэхэмжлэх №',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Хайлт арилгах',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(search.clear),
                              ),
                      ),
                    ),
                  ),
                  if (cameraScanAvailable) ...[
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Камераар уншуулах',
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: scan,
                    ),
                  ],
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: PopupMenuButton<_CountFilter>(
                      tooltip: 'Тооллогын шүүлт',
                      initialValue: filter,
                      onSelected: (v) => setState(() => filter = v),
                      itemBuilder: (ctx) => [
                        for (final option in _CountFilter.values)
                          PopupMenuItem(
                            value: option,
                            child: Text(option.title),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.filter_list,
                              size: 18,
                              color: _accent,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${filter.title} · ${results.length}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: _accent,
                                ),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.add_a_photo_outlined, size: 19),
                    label: const Text('Барааны хүсэлт'),
                    onPressed: request,
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Бараа олдсонгүй.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (filter != _CountFilter.all)
                      TextButton(
                        onPressed: () =>
                            setState(() => filter = _CountFilter.all),
                        child: const Text('Бүх мөрийг харах'),
                      )
                    else
                      const Text(
                        'Хайрцгийн зургийг хавсаргаж хүсэлт илгээнэ үү.',
                        textAlign: TextAlign.center,
                      ),
                    if (shelf.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => shelf = ''),
                        child: const Text('Бүх байршлаас хайх'),
                      ),
                  ],
                )
              : ListView.builder(
                  key: ValueKey((search.text, shelf, filter)),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  itemCount: results.length,
                  itemBuilder: (_, i) {
                    final l = results[i];
                    return Card(
                      shape: _panelShape,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        title: Text(
                          l.product.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (l.invoice.isNotEmpty)
                              Text(
                                'Нэхэмжлэх № ${l.invoice}',
                                style: const TextStyle(
                                  color: _accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            Text(
                              _countDescription(
                                l,
                                expiry: book.entries[keys[l]]?.expiry,
                                includeInvoice: false,
                              ),
                            ),
                            if (local(l))
                              Text(
                                inventory.catalogOnly.contains(l)
                                    ? 'Каталог · Үлдэгдэлтэй холбогдоогүй · Зөвхөн CSV'
                                    : 'Үлдэгдлийн ID тодорхойгүй · Зөвхөн CSV',
                                style: const TextStyle(
                                  color: warningInk,
                                  fontSize: 12,
                                ),
                              ),
                            if (book.entries[keys[l]] case final recorded?)
                              Text(
                                'Тоолсон ${recorded.value} ш',
                                style: const TextStyle(
                                  color: _accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                        trailing: Icon(
                          counted(l)
                              ? Icons.check_circle
                              : Icons.add_circle_outline,
                          color: _accent,
                        ),
                        onTap: () => count(l),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  bool saving = false;
  Future<void> submitReport() async {
    if (saving || book.entries.isEmpty) return;
    final snapshot = Map.of(book.entries)..removeWhere((_, e) => local(e.line));
    if (snapshot.isEmpty) return;
    final rows = [
      for (final e in snapshot.entries)
        <String, dynamic>{
          'stock_id': inventory.ids[e.value.line]!,
          'expected': e.value.line.qty,
          'counted': e.value.value,
          if (e.value.expiry.isNotEmpty) 'expiration_date': e.value.expiry,
          'at': e.value.at.toUtc().toIso8601String(),
        },
    ];
    setState(() => saving = true);
    try {
      final reply = await hub.api.counts(hub.branchId, rows: rows);
      final id = reply['data']?['id'];
      if (id == null) throw const FormatException();
      for (final e in snapshot.entries) {
        if (book.entries[e.key] == e.value) book.entries.remove(e.key);
      }
      book.save();
      if (mounted)
        _notice(
          context,
          'Тооллого #$id админд илгээгдлээ. Батлахыг хүлээж байна.',
        );
    } catch (e) {
      if (mounted)
        _notice(
          context,
          '${e.toString().replaceFirst('Exception: ', '')} Мөрүүдийг арилгаагүй. Түүхээ шалгана уу.',
          failed: true,
        );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void history() => Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => _CountHistory(hub)),
  );
  Widget review() {
    final entries = book.entries.entries.toList().reversed.toList();
    final n = entries.length;
    final offline = entries.where((e) => local(e.value.line)).length;
    if (n == 0) return const Center(child: Text('Хянах тооллого алга.'));
    return Column(
      children: [
        if (offline > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Text(
              '$offline мөрийг зөвхөн CSV файлд хадгална. Админд илгээх ${n - offline} мөр байна.',
              style: const TextStyle(color: warningInk),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.download),
              onPressed: export,
              label: const Text('Тооллого CSV татах'),
            ),

            FilledButton.icon(
              icon: const Icon(Icons.cloud_done_outlined),
              label: Text(saving ? 'Хадгалж байна…' : 'Батлуулахаар илгээх'),
              onPressed: saving || n == offline ? null : submitReport,
            ),
          ],
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: n,
            itemBuilder: (_, i) {
              final e = entries[i];
              final l = e.value.line;
              final expected = l.qty;
              final actual = e.value.value;
              return Card(
                shape: _panelShape,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${l.product.name} · ${_countDescription(l, expiry: e.value.expiry)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (local(l))
                        const Text(
                          'Зөвхөн CSV',
                          style: TextStyle(color: warningInk),
                        ),
                      if (l.expiry != e.value.expiry)
                        Text(
                          'Системийн огноо · ${l.expiry.isEmpty ? "Бүртгээгүй" : l.expiry}',
                          style: const TextStyle(color: warningInk),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Систем ${_stockText(expected)} · Тоолсон $actual · Зөрүү ${_stockText(actual - expected)}',
                        style: TextStyle(
                          color: actual == expected ? _accent : warningInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: saving ? null : () => count(l),
                            child: const Text('Засах'),
                          ),
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => setState(() {
                                    book.entries.remove(e.key);
                                    book.save();
                                  }),
                            child: const Text('Тооллогыг цуцлах'),
                          ),
                        ],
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Тооллого'),
          Text(
            hub.location,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _subtle, fontSize: 12),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Миний тооллогууд',
          icon: const Icon(Icons.history),
          onPressed: history,
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: const _SessionBadge(),
        ),
      ],
      bottom: TabBar(
        controller: tabs,
        labelPadding: EdgeInsets.zero,
        tabs: [
          const Tab(text: 'Тоолох'),
          const Tab(text: 'Зөрүү хянах'),
          Tab(text: 'Хүсэлт (${book.requests.length})'),
        ],
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(
            children: [
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          book.invalidated > 0
                              ? 'Үлдэгдэл өөрчлөгдсөн ${book.invalidated} мөрийг дахин тоолно уу.'
                              : book.persistent
                              ? 'Ноорог энэ төхөөрөмжид хадгалагдана.'
                              : 'Ноорог энэ цонхонд түр хадгалагдана.',
                          style: TextStyle(
                            color: book.invalidated > 0 ? warningInk : _subtle,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.shelves, size: 18),
                        onPressed: saving
                            ? null
                            : () => hub.shelves(context, count: true),
                        label: const Text('Тавиурын тооллого'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: TabBarView(
                  controller: tabs,
                  children: [
                    countList(),
                    review(),
                    _RequestList(requests: book.requests, onAdd: request),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

String _countDescription(
  _StockLine l, {
  String? expiry,
  bool includeExpiry = true,
  bool includeInvoice = true,
}) {
  final invoice = _invoiceNumber(l.product.apiStock ?? const {});
  return [
    l.product.reference,
    l.variant,
    if ((l.product.apiStock?['weight'] ?? '').toString().isNotEmpty)
      '${l.product.apiStock!['weight']}',
    l.lot,
    if (includeInvoice && invoice.isNotEmpty) 'Нэхэмжлэх № $invoice',
    l.address,
    if (l.product.reference != l.product.barcode) l.product.barcode,
    if (includeExpiry) _expiryCaption(expiry ?? l.expiry),
  ].where((s) => s.isNotEmpty).join(' · ');
}

class _CountExpiryField extends StatefulWidget {
  const _CountExpiryField({required this.initial, required this.onChanged});
  final String initial;
  final ValueChanged<String?> onChanged;
  @override
  State<_CountExpiryField> createState() => _CountExpiryFieldState();
}

class _CountExpiryFieldState extends State<_CountExpiryField> {
  late final input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> choose() async {
    final initial =
        _warehouseExpiry({'expiration_date': input.text}) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.year < 1900 ? initial : DateTime(1900),
      lastDate: initial.year >= 2100 ? initial : DateTime(2100),
    );
    if (!mounted || picked == null) return;
    input.text = _opsDate(picked);
    widget.onChanged(input.text);
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: input,
    keyboardType: TextInputType.datetime,
    onChanged: (value) => widget.onChanged(_countExpiry(value)),
    decoration: InputDecoration(
      labelText: 'Дуусах огноо',
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: 'YYYY-MM эсвэл YYYY-MM-DD',
      errorText: _countExpiry(input.text) == null
          ? 'YYYY-MM эсвэл YYYY-MM-DD'
          : null,
      suffixIcon: IconButton(
        tooltip: 'Дуусах огноо сонгох',
        icon: const Icon(Icons.calendar_month_outlined),
        onPressed: choose,
      ),
    ),
  );
}

class _CountQuantity extends StatefulWidget {
  const _CountQuantity({
    required this.line,
    required this.local,
    this.previous,
  });
  final bool local;
  final _StockLine line;
  final _CountEntry? previous;
  @override
  State<_CountQuantity> createState() => _CountQuantityState();
}

class _CountQuantityState extends State<_CountQuantity> {
  late final amount = TextEditingController(
    text: widget.previous?.value.toString(),
  );
  late String? expiry = widget.previous?.expiry ?? widget.line.expiry;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  void step(int delta) {
    final n = int.tryParse(amount.text) ?? 0;
    amount.text = (n + delta).clamp(0, 999999999).toString();
    setState(() => error = null);
  }

  void save(bool next) {
    if (expiry == null) return;
    final raw = amount.text.trim();
    if (!RegExp(r'^\d{1,9}$').hasMatch(raw)) {
      setState(() => error = '0 эсвэл эерэг бүхэл тоо оруулна уу.');
      return;
    }
    Navigator.pop(context, (
      value: int.parse(raw),
      expiry: expiry!,
      next: next,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    scrollable: true,
    title: Text(
      widget.line.product.name,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.local)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Энэ мөрийг зөвхөн CSV файлд хадгална. Админд илгээхгүй.',
                style: TextStyle(color: warningInk),
              ),
            ),
          if (_countDescription(widget.line, includeExpiry: false)
              case final details when details.isNotEmpty) ...[
            Text(details),
            const SizedBox(height: 18),
          ],
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Нэгээр хасах',
                onPressed: () => step(-1),
                icon: const Icon(Icons.remove),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: amount,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => save(true),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(labelText: 'Тоолсон тоо'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Нэгээр нэмэх',
                onPressed: () => step(1),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (error != null)
            Text(error!, style: const TextStyle(color: errorInk)),
          const SizedBox(height: 18),
          _CountExpiryField(
            initial: widget.previous?.expiry ?? widget.line.expiry,
            onChanged: (date) => setState(() => expiry = date),
          ),
          if (expiry != null &&
              expiry != widget.line.expiry &&
              widget.line.expiry.isNotEmpty)
            Text(
              'Системийн огноо · ${widget.line.expiry}',
              style: const TextStyle(color: warningInk),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: expiry == null ? null : () => save(true),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Хадгалаад үргэлжлүүлэх'),
            ),
          ),
          TextButton(
            onPressed: expiry == null ? null : () => save(false),
            child: Text('Хадгалаад зөрүү харах'),
          ),
        ],
      ),
    ),
  );
}

class _CountHistory extends StatefulWidget {
  const _CountHistory(this.hub, {this.id});
  final _OperationsHub hub;
  final String? id;
  @override
  State<_CountHistory> createState() => _CountHistoryState();
}

class _CountHistoryState extends State<_CountHistory> {
  Future<List<_Row>> load() async {
    final hub = widget.hub;
    final rows = _asMapList(await hub.api.counts(hub.branchId, id: widget.id));
    bool allowed(_Row row) => _matchesBranch(
      row,
      hub.branchId,
      refs: hub.branches,
      allowUnscoped: true,
    );
    if (widget.id != null && rows.any((row) => !allowed(row))) {
      throw const FormatException('Тайлангийн салбар зөрж байна.');
    }
    return rows.where(allowed).toList();
  }

  late Future<List<_Row>> rows = load();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.id == null ? 'Миний тооллогууд' : 'Тооллого #${widget.id}',
      ),
    ),
    body: SafeArea(
      child: FutureBuilder<List<_Row>>(
        future: rows,
        builder: (_, snap) {
          if (snap.hasError)
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  rows = load();
                }),
                child: const Text('Тайлан татаж чадсангүй. Дахин оролдох'),
              ),
            );
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final data = snap.data!;
          if (data.isEmpty)
            return const Center(child: Text('Хадгалсан тайлан алга.'));
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: data.length,
            separatorBuilder: (_, i) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final r = data[i];
              if (widget.id == null) {
                final date = DateTime.parse(r['saved'])
                    .toLocal()
                    .toString()
                    .substring(0, 16);
                return ListTile(
                  title: Text('${widget.hub.location} · #${r['id']}'),
                  subtitle: Text(
                    "$date · ${r['n']} мөр · ${switch (r['status']) {
                      'approved' => 'Баталсан',
                      'rejected' => 'Буцаасан · ${r['reason']}',
                      _ => 'Хүлээгдэж байна',
                    }}",
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          _CountHistory(widget.hub, id: '${r['id']}'),
                    ),
                  ),
                );
              }
              final diff =
                  num.parse('${r['counted']}') - num.parse('${r['expected']}');
              return ListTile(
                title: Text(_countLineTitle(r)),
                subtitle: Text(
                  "Систем ${r['expected']} · Тоолсон ${r['counted']} · Зөрүү ${_stockText(diff)}",
                  style: TextStyle(color: diff == 0 ? _accent : warningInk),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
