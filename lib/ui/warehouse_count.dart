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

// Only a stock/shelf or receipt date can prefill a physical reading.
// A variant reference stays visible without modifying the report or draft.
Widget _countDate(_StockLine line, {String? reading}) {
  final actual = reading ?? line.expiry;
  final reference =
      actual.isEmpty && line.expiry.isEmpty && line.variantExpiry.isNotEmpty;
  final date = reference ? line.variantExpiry : actual;
  final parsed = date == line.expiry
      ? line.date
      : _warehouseExpiry({'expiration_date': date});
  final days = parsed == null ? null : _daysUntil(parsed);
  final text = reference
      ? 'Хувилбарын дуусах огноо · $date'
      : _expiryCaption(date);
  final (color, background, status) = switch (days) {
    int d when d < 0 => (errorInk, errorSurface, 'Хэтэрсэн'),
    0 => (warningInk, warningSurface, 'Өнөөдөр'),
    int d when d <= 30 => (warningInk, warningSurface, '$days хоног үлдсэн'),
    _ when actual != line.expiry => (warningInk, warningSurface, ''),
    _ when reference => (violet, violet.withValues(alpha: .08), ''),
    null => (muted, inputSurface, ''),
    _ => (green, activeSurface, ''),
  };
  return Container(
    margin: const EdgeInsets.only(top: 3),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          days != null && days < 0
              ? Icons.event_busy_outlined
              : Icons.event_outlined,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            _joinFields([text, status]),
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CountBook {
  _CountBook(this.storageKey);
  final String storageKey;
  bool persistent = kIsWeb;
  bool restored = false;
  int invalidated = 0;

  bool get hasShelfDraft {
    if (restored || !persistent)
      return entries.keys.any((key) => key.contains('shelf:'));
    try {
      return readCountDraft(storageKey)?.contains('shelf:') == true;
    } catch (_) {
      return true;
    }
  }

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
  different('Зөрүүтэй'),
  local('Зөвхөн CSV');

  const _CountFilter(this.title);
  final String title;
}

// Products control presentation only. Each shelf and lot keeps its own
// _StockLine, draft key and submission eligibility.
class _CountCodes {
  _CountCodes(_Row row)
    : sku = _linkedId([row['variant_sku'], row['sku']]) ?? '',
      ref =
          _linkedId([
            row['variant_ref'],
            row['ref_number'],
            row['refNumber'],
            row['reference'],
            row['ref'],
          ]) ??
          '',
      code =
          _linkedId([
            row['variant_code'],
            row['variantCode'],
            row['product_code'],
            row['productCode'],
            row['code'],
          ]) ??
          '';
  final String sku, ref, code;

  String label([_CountCodes? parent]) => _joinFields([
    if (code.isNotEmpty && code != parent?.code) 'Код $code',
    if (ref.isNotEmpty && ref != parent?.ref) 'REF $ref',
    if (sku.isNotEmpty && sku != parent?.sku) 'SKU $sku',
  ]);
}

class _CountProduct {
  _CountProduct(this.name, this.codes);
  final String name;
  final _CountCodes codes;
  final variants = <String, List<_StockLine>>{};

  // One plain lot goes straight to quantity entry without an empty submenu.
  bool get direct => variants.length == 1 && variants['']?.length == 1;
}

// A printed REF may appear as AB-104 on the box and AB104 in a scan.
final _countSeparators = RegExp(r'[-_./]');
String _countCompact(String s) => s.replaceAll(_countSeparators, '');

class _CountMatch {
  _CountMatch(
    this.product,
    this.codes,
    this.variant,
    _StockLine line,
    _Row? details,
  ) {
    final fields = [
      product.name,
      product.codes.label(),
      codes.label(),
      line.search,
      _countVariant(line),
      _countAddress(line),
      line.invoice,
      // Keep alternate attributes of this variant. Internal IDs and sibling
      // barcodes would create false hits, especially for short numeric codes.
      if (details != null)
        for (final field in const ['color', 'size', 'unit']) ...[
          details[field],
          details['${field}Code'],
          details['${field}_code'],
        ],
    ].whereType<Object>().join(' ').toLowerCase();
    search = _countCompact(fields);
  }
  final _CountProduct product;
  final _CountCodes codes;
  final String variant;
  late final String search;
}

class _CountInventory {
  final index = <_StockLine, _CountMatch>{};
  final lines = <_StockLine>[];
  final lots = <_StockLine, _CountLot>{};
  final issues = <_StockLine, String>{};
  final catalogOnly = <_StockLine>{};

  _CountInventory(_OperationsHub hub, _ShelfData? shelfData) {
    bool allowed(_Row row) => _matchesBranch(
      row,
      hub.branchId,
      refs: hub.branches,
      allowUnscoped: true,
    );
    String productId(_Row c) =>
        _countId(c['product_id'] ?? c['productId'] ?? c['id']);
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
        'variant_code': _linkedId([
          v['variant_code'],
          v['variantCode'],
          v['code'],
        ]),
        'variant_ref': _linkedId([
          v['ref_number'],
          v['refNumber'],
          v['reference'],
          v['ref'],
        ]),
        'variant_sku': v['sku'],
      };
      if (details.values.every((value) => value == null || value == '')) {
        details['variant_name'] = 'Хувилбар $variant';
      }
      final referenceDate = _variantExpiry(v);
      if (referenceDate.isNotEmpty) {
        details['variant_expiration_date'] = referenceDate;
      }
      return fields
        ..addAll(details)
        ..['variant_id'] = variant;
    }

    final stocked = <String, Set<String>>{};
    final placements = _CountShelves(hub, shelfData);
    for (final balance in placements.stock) {
      final split = placements.split(balance);
      final lot = split.issue == null
          ? _CountLot(
              _countStockKey(balance)!,
              _amount(balance['quantity']) ?? 0,
            )
          : null;
      for (final row in split.rows) {
        final key = _countId(row['product_id'] ?? row['productId']);
        var variant = _countVariantId(row);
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
        final barcode = _linkedId([row['barcode'], row['barCode']]);
        final line = _StockLine(
          Product.fromApi(
            {
              ...fields,
              ...row,
              if (variant.isNotEmpty) 'variant_id': variant,
              for (final e in fields.entries)
                if (row[e.key] == null || row[e.key] == '') e.key: e.value,
              if (barcode != null) 'barcode': barcode,
            }..remove('variants'),
          ),
        );
        lines.add(line);
        (stocked[key] ??= {}).add(variant);
        if (lot != null) {
          lots[line] = lot;
          lot.lines.add(line);
        } else {
          issues[line] = split.issue!;
        }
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
    final groups = <Object, _CountProduct>{};
    for (final line in lines) {
      final row = line.product.apiStock!;
      final key = _countId(row['product_id'] ?? row['productId']);
      final parent = products[key];
      final id = _countVariantId(row);
      final variant = id.isEmpty ? _countVariant(line) : id;
      _CountProduct group() => _CountProduct(
        _linkedId([parent?['name'], parent?['mnName']]) ?? line.product.name,
        _CountCodes(
          parent ?? {'product_code': row['product_code'] ?? row['productCode']},
        ),
      );
      // Missing IDs and duplicate names are never evidence of common stock.
      final product = groups.putIfAbsent(key.isEmpty ? line : key, group);
      (product.variants[variant] ??= []).add(line);
      index[line] = _CountMatch(
        product,
        _CountCodes(row),
        variant,
        line,
        variants[key]?[id],
      );
    }
    lines
      ..clear()
      ..addAll(groups.values.expand((p) => p.variants.values.expand((v) => v)));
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
  final expansion = <_CountProduct, bool>{};
  bool isOpen(_CountProduct product) =>
      expansion[product] ?? search.text.trim().isNotEmpty;

  void resetSearch([String text = '']) {
    expansion.clear();
    search.text = text;
  }

  _OperationsHub get hub => widget.hub;
  _CountBook get book => hub.book;
  final keys = <_StockLine, String>{};
  late final _CountInventory inventory;
  bool loadingShelves = true, shelfFailed = false, needsShelves = false;
  List<_StockLine> get lines => inventory.lines;
  late final List<String> shelves;
  final shelfNames = <String, String>{};
  String scope(_StockLine line) {
    final id = _countLocation(line);
    return id.isNotEmpty ? 'location/$id' : line.address;
  }

  String shelf = '';
  _CountFilter filter = _CountFilter.all;
  bool counted(_StockLine line) => book.entries.containsKey(keys[line]);
  bool different(_StockLine line) {
    final entry = book.entries[keys[line]];
    return entry != null &&
        (entry.value != line.qty || entry.expiry != line.expiry);
  }

  bool local(_StockLine line) => !inventory.lots.containsKey(line);
  @override
  void initState() {
    super.initState();
    tabs.addListener(() {
      if (tabs.index != 0 && focus.hasFocus) focus.unfocus();
    });
    _initialize();
  }

  Future<void> _initialize() async {
    _ShelfData? data;
    if (hub.stock.isNotEmpty) {
      try {
        data = await _loadShelfData(hub.api, hub.branchId, hub.branches);
      } on Exception {
        if (!mounted) return;
        shelfFailed = true;
        // Never discard a split draft on a temporary shelf-service outage.
        if (book.hasShelfDraft) {
          setState(() {
            loadingShelves = false;
            needsShelves = true;
          });
          return;
        }
      }
    }
    if (!mounted) return;
    inventory = _CountInventory(hub, data);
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
        if (_countLocation(l).isNotEmpty || l.shelf.isNotEmpty) ...[
          'shelf:',
          _countLocation(l),
          l.shelf,
        ],
      ]);
      final n = occurrences.update(id, (n) => n + 1, ifAbsent: () => 1);
      keys[l] = '$id#$n';
    }
    book.restore(keys);
    for (final line in lines) {
      final key = scope(line);
      if (key.isNotEmpty) shelfNames[key] = _countAddress(line);
    }
    shelves = shelfNames.keys.toList()
      ..sort((a, b) => shelfNames[a]!.compareTo(shelfNames[b]!));
    setState(() {
      loadingShelves = false;
      needsShelves = false;
      shelfFailed = data == null && hub.stock.isNotEmpty;
    });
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
    focus.unfocus();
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
          shelf: shelfNames[shelf] ?? '',
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      book.requests.insert(0, result);
      resetSearch();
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
      if (search.text.isNotEmpty) resetSearch();
      expansion[inventory.index[l]!.product] = true;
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
    final terms = _searchTerms(search.text).map(_countCompact).toList();
    if (terms.any((s) => s.isEmpty)) return [];
    return lines
        .where(
          (l) =>
              (shelf.isEmpty || scope(l) == shelf) &&
              switch (filter) {
                _CountFilter.all => true,
                _CountFilter.pending => !counted(l),
                _CountFilter.counted => counted(l),
                _CountFilter.local => local(l),
                _CountFilter.different => different(l),
              } &&
              terms.every(inventory.index[l]!.search.contains),
        )
        .toList();
  }

  Future<void> submit(String value) async {
    final code = value.trim();
    if (saving || code.isEmpty) return;
    // A printed shelf QR contains the location ID. A product code instead
    // narrows to matching placements and never picks the first shelf silently.
    if (shelfNames.containsKey('location/$code') &&
        !lines.any((l) => l.product.barcode == code)) {
      setState(() {
        shelf = 'location/$code';
        filter = _CountFilter.all;
        resetSearch();
      });
      focus.requestFocus();
      return;
    }
    final results = matches();
    final exact = results.where((l) => l.product.barcode == code).toList();
    final choices = exact.isEmpty ? results : exact;
    if (choices.length == 1) {
      await count(choices.single);
      return;
    }
    if (choices.isEmpty || exact.isEmpty) return;
    final selected = await showDialog<_StockLine>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        title: const Text('Тавиур, лот сонгох'),
        content: SizedBox(
          width: 500,
          height: math.min(390.0, choices.length * 115.0),
          child: ListView.separated(
            itemCount: choices.length,
            separatorBuilder: (_, i) => const Divider(),
            itemBuilder: (_, i) {
              final line = choices[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _joinFields([
                    _countAddress(line),
                    '${_stockText(line.qty)} ш',
                  ]),
                  style: const TextStyle(
                    color: aquaGlow,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  _joinFields([
                    line.product.name,
                    _countVariant(line),
                    inventory.index[line]!.codes.label(),
                    line.lot,
                    line.invoice,
                    _optionExpiry(line.product.apiStock),
                  ]),
                ),
                trailing: Icon(
                  counted(line)
                      ? Icons.check_circle_outline
                      : Icons.chevron_right,
                ),
                onTap: () => Navigator.pop(ctx, line),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Болих'),
          ),
        ],
      ),
    );
    if (mounted && selected != null) await count(selected);
  }

  Future<void> scan() async {
    final code = await scanCameraCode();
    if (!mounted || code == null || code.trim().isEmpty) return;
    setState(() => resetSearch(code.trim()));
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
      'REF',
      'Код',
      'Барааны REF',
      'Барааны SKU',
      'Барааны код',
    ]);
    for (final e in book.entries.values) {
      final l = e.line;
      final match = inventory.index[l]!;
      write([
        hub.location,
        hub.userName,
        e.at.toIso8601String(),
        l.product.name,
        match.codes.sku,
        l.product.barcode,
        _countVariant(l),
        l.lot,
        _invoiceNumber(l.product.apiStock ?? const {}),
        l.expiry,
        e.expiry,
        _countAddress(l),
        _stockText(l.qty),
        '${e.value}',
        _stockText(e.value - l.qty),
        local(l) ? 'Зөвхөн CSV' : 'Үлдэгдэлтэй холбосон',
        match.codes.ref,
        match.codes.code,
        match.product.codes.ref,
        match.product.codes.sku,
        match.product.codes.code,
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

  Widget _progress(int total, int done, int different, bool wide) {
    final ratio = total == 0 ? 0.0 : done / total;
    // Progress describes the selected location. Typing a barcode or changing
    // the queue filter should never make a shelf look complete.
    Widget metric(
      _CountFilter mode,
      String label,
      int value,
      Color accent,
      IconData icon,
    ) {
      final active = filter == mode;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          child: InkWell(
            key: ValueKey('count-${mode.name}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                setState(() => filter = active ? _CountFilter.all : mode),
            child: Ink(
              decoration: BoxDecoration(
                color: active ? accent.withValues(alpha: .12) : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: active ? accent : Colors.transparent),
              ),
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 16 : 4,
                vertical: 8,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (wide) ...[
                    Icon(icon, size: 22, color: accent),
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: Column(
                      crossAxisAlignment: wide
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        Text(
                          '$value',
                          style: TextStyle(
                            fontSize: wide ? 23 : 19,
                            fontWeight: FontWeight.w700,
                            color: accent,
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: wide ? 13 : 12,
                              color: active ? accent : muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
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

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [activeSurface, panelColor, panelColor],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _rule),
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.fromLTRB(wide ? 18 : 10, 5, wide ? 12 : 5, 5),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${(ratio * 100).floor()}%',
                          style: TextStyle(
                            color: _accent,
                            fontSize: wide ? 25 : 20,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        if (wide) ...[
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              '$done / $total тоолсон',
                              style: const TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                      value: ratio,
                      color: _accent,
                      backgroundColor: lineColor,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                      semanticsLabel: 'Тооллогын явц',
                    ),
                    if (!wide) ...[
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$done / $total тоолсон',
                          style: const TextStyle(
                            color: ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: wide ? 20 : 10),
              metric(
                _CountFilter.pending,
                'Үлдсэн',
                total - done,
                aquaGlow,
                Icons.timelapse_rounded,
              ),
              metric(
                _CountFilter.different,
                'Зөрүүтэй',
                different,
                different == 0 ? muted : warningInk,
                Icons.compare_arrows_rounded,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _location() => DecoratedBox(
    decoration: BoxDecoration(
      color: inputSurface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: lineColor),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          const Icon(Icons.location_on_outlined, color: aquaGlow, size: 19),
          const SizedBox(width: 7),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: shelf,
                dropdownColor: deepSpaceMid,
                borderRadius: BorderRadius.circular(12),
                icon: const Icon(Icons.expand_more, size: 19, color: muted),
                style: const TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
                items: [
                  for (final s in ['', ...shelves])
                    DropdownMenuItem(
                      value: s,
                      child: Text(
                        s.isEmpty ? 'Бүх байршил' : shelfNames[s]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => shelf = v ?? ''),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _search() => Row(
    children: [
      Expanded(
        child: TextField(
          controller: search,
          focusNode: focus,
          onChanged: (_) => setState(expansion.clear),
          onSubmitted: submit,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Нэр, хувилбар, код, REF, SKU, баркод',
            hintStyle: const TextStyle(color: muted, fontSize: 14),
            contentPadding: const EdgeInsets.symmetric(
              vertical: 13,
              horizontal: 12,
            ),
            prefixIcon: const Icon(Icons.search_rounded, color: aquaGlow),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Хайлт арилгах',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      setState(resetSearch);
                      focus.requestFocus();
                    },
                  ),
          ),
        ),
      ),
      if (cameraScanAvailable) ...[
        const SizedBox(width: 8),
        IconButton.filled(
          tooltip: 'Камераар уншуулах',
          icon: const Icon(Icons.qr_code_scanner, color: panelColor),
          style: IconButton.styleFrom(
            backgroundColor: green,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          onPressed: scan,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        ),
      ],
    ],
  );

  Widget _filter(int length) => PopupMenuButton<_CountFilter>(
    tooltip: 'Тооллогын шүүлт',
    initialValue: filter,
    onSelected: (v) => setState(() => filter = v),
    itemBuilder: (ctx) => [
      for (final option in _CountFilter.values)
        PopupMenuItem(value: option, child: Text(option.title)),
    ],
    child: Container(
      height: 46,
      decoration: BoxDecoration(
        color: filter == _CountFilter.all ? deepSpaceMid : activeSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.filter_list, size: 18, color: _accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${filter.title} · $length',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: _accent,
                fontSize: 13,
              ),
            ),
          ),
          const Icon(Icons.arrow_drop_down, size: 18, color: _accent),
        ],
      ),
    ),
  );

  bool get showActions =>
      MediaQuery.viewInsetsOf(context).bottom == 0 &&
      MediaQuery.sizeOf(context).height >= 430;
  Widget _empty() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      const Icon(Icons.manage_search_outlined, size: 32, color: muted),
      const SizedBox(height: 6),
      Text(
        search.text.trim().isNotEmpty
            ? 'Бараа олдсонгүй.'
            : switch (filter) {
                _CountFilter.different => 'Зөрүүтэй мөр алга.',
                _CountFilter.pending => 'Тоолоогүй мөр алга.',
                _CountFilter.counted => 'Тоолсон мөр алга.',
                _ => 'Бараа олдсонгүй.',
              },
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 17,
          color: ink,
        ),
      ),
      if (filter != _CountFilter.all)
        TextButton(
          onPressed: () => setState(() => filter = _CountFilter.all),
          child: const Text('Бүх мөрийг харах'),
        )
      else
        const Text(
          'Хайрцгийн зургийг хавсаргаж хүсэлт илгээнэ үү.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted),
        ),
      if (!showActions)
        TextButton.icon(
          onPressed: saving ? null : request,
          icon: const Icon(Icons.add_a_photo_outlined),
          label: const Text('Барааны хүсэлт'),
        ),
      if (shelf.isNotEmpty)
        TextButton(
          onPressed: () => setState(() => shelf = ''),
          child: const Text('Бүх байршлаас хайх'),
        ),
    ],
  );

  Widget _columns(
    Widget product,
    Widget location,
    Widget invoice,
    Widget state,
  ) => Row(
    children: [
      Expanded(flex: 5, child: product),
      const SizedBox(width: 12),
      Expanded(flex: 3, child: location),
      const SizedBox(width: 12),
      Expanded(flex: 4, child: invoice),
      const SizedBox(width: 12),
      SizedBox(width: 135, child: state),
    ],
  );

  Widget _productRow(_CountProduct product, List<_StockLine> rows, bool wide) {
    final open = isOpen(product);
    final done = rows.where(counted).length;
    final differs = rows.any(different);
    final color = differs
        ? warningInk
        : done > 0
        ? _accent
        : muted;
    final variants = rows.map((l) => inventory.index[l]!.variant).toSet()
      ..remove('');
    final subtitle = _joinFields([
      product.codes.label(),
      if (variants.isNotEmpty) '${variants.length} хувилбар',
      if (variants.length != rows.length) '${rows.length} мөр',
    ]);
    final label = Row(
      children: [
        Icon(open ? Icons.expand_more : Icons.chevron_right, color: _accent),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: const TextStyle(
                  color: ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final progress = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$done / ${rows.length}',
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 6),
        Icon(
          differs
              ? Icons.difference_outlined
              : done == rows.length
              ? Icons.check_circle_outline
              : Icons.checklist,
          size: 20,
          color: color,
        ),
      ],
    );
    Widget summary(Iterable<String> values, String suffix) {
      if (open) return const SizedBox.shrink();
      final all = values.where((v) => v.isNotEmpty).toSet();
      return Text(
        all.isEmpty
            ? '—'
            : all.length == 1
            ? all.single
            : '${all.length} $suffix',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: muted,
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
      );
    }

    return Semantics(
      expanded: open,
      button: true,
      child: InkWell(
        onTap: () => setState(() => expansion[product] = !open),
        child: Ink(
          color: open ? activeSurface : panelColor,
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 18 : 12,
            vertical: 12,
          ),
          child: wide
              ? _columns(
                  label,
                  summary(rows.map(_countAddress), 'байршил'),
                  summary(rows.map((l) => l.invoice), 'нэхэмжлэх'),
                  progress,
                )
              : Row(
                  children: [
                    Expanded(child: label),
                    const SizedBox(width: 8),
                    progress,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _countRow(_StockLine line, bool wide) {
    final entry = book.entries[keys[line]];
    final changed = different(line);
    final color = entry == null
        ? aquaGlow
        : changed
        ? warningInk
        : _accent;
    final match = inventory.index[line]!;
    final child = !match.product.direct;
    final variant = _countVariant(line);
    final details = _joinFields([
      match.codes.label(child ? match.product.codes : null),
      if (line.product.barcode != variant) line.product.barcode,
    ]);
    const sub = TextStyle(color: muted, fontSize: 13, height: 1.45);
    final product = Padding(
      padding: EdgeInsets.only(left: child ? (wide ? 32 : 12) : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            child && variant.isNotEmpty
                ? 'Хувилбар · $variant'
                : line.product.name,
            style: const TextStyle(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          if (details.isNotEmpty) Text(details, style: sub),
        ],
      ),
    );
    final address = _joinFields([
      _countAddress(line),
      if (!inventory.catalogOnly.contains(line)) '${_stockText(line.qty)} ш',
      if (line.lot.isNotEmpty) 'Лот ${line.lot}',
    ]);
    final invoice = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.invoice.isNotEmpty)
          Text(
            'Нэхэмжлэх № ${line.invoice}',
            style: sub.copyWith(color: aquaGlow, fontWeight: FontWeight.w600),
          ),
        _countDate(line, reading: entry?.expiry),
      ],
    );
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (entry != null || wide) ...[
          Flexible(
            child: Text(
              entry == null ? 'Оруулах' : 'Тоолсон ${entry.value} ш',
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Icon(
          entry == null
              ? Icons.add_circle_outline
              : changed
              ? Icons.difference_outlined
              : Icons.check_circle_outline,
          color: color,
          size: 21,
        ),
      ],
    );
    return InkWell(
      onTap: saving ? null : () => count(line),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (wide)
              _columns(
                product,
                Text(address.isEmpty ? '—' : address, style: sub),
                invoice,
                status,
              )
            else ...[
              Row(
                children: [
                  Expanded(child: product),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 107),
                    child: status,
                  ),
                ],
              ),
              if (address.isNotEmpty) Text(address, style: sub),
              invoice,
            ],
            if (local(line))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  inventory.catalogOnly.contains(line)
                      ? 'Каталог · Үлдэгдэлтэй холбогдоогүй · Зөвхөн CSV'
                      : '${inventory.issues[line]} · Зөвхөн CSV',
                  style: const TextStyle(color: warningInk, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget countList() {
    final results = matches();
    final grouped = <_CountProduct, List<_StockLine>>{};
    for (final line in results) {
      (grouped[inventory.index[line]!.product] ??= []).add(line);
    }
    // Flatten the visible rows so long variant lists stay lazily built.
    final visible = <Object>[];
    for (final product in grouped.keys) {
      if (!product.direct) {
        visible.add(product);
        if (!isOpen(product)) continue;
      }
      visible.addAll(grouped[product]!);
    }
    final scoped = shelf.isEmpty
        ? lines
        : lines.where((line) => scope(line) == shelf).toList();
    final done = shelf.isEmpty
        ? book.entries.length
        : scoped.where(counted).length;
    final changed = book.entries.values
        .where(
          (e) => (shelf.isEmpty || scope(e.line) == shelf) && different(e.line),
        )
        .length;
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 850;
        final compact = size.maxHeight < 360;
        final pad = wide ? 20.0 : 12.0;
        return Padding(
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 10),
          child: Column(
            children: [
              if (!compact) ...[
                _progress(scoped.length, done, changed, wide),
                const SizedBox(height: 10),
              ],
              if (wide)
                Row(
                  children: [
                    Expanded(flex: 2, child: _search()),
                    const SizedBox(width: 12),
                    Expanded(child: _location()),
                    const SizedBox(width: 12),
                    SizedBox(width: 172, child: _filter(results.length)),
                  ],
                )
              else ...[
                _search(),
                if (size.maxHeight >= 210) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _location()),
                      const SizedBox(width: 8),
                      Flexible(
                        fit: FlexFit.loose,
                        child: _filter(results.length),
                      ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: 10),
              Expanded(
                child: Material(
                  color: panelColor,
                  shape: _panelShape,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      if (wide && !compact)
                        Container(
                          color: deepSpaceMid,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          child: DefaultTextStyle(
                            style: const TextStyle(
                              color: muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            child: _columns(
                              const Text('Бараа / Баркод'),
                              const Text('Байршил / Лот'),
                              const Text('Нэхэмжлэх / Хугацаа'),
                              const Text('Төлөв', textAlign: TextAlign.end),
                            ),
                          ),
                        ),
                      Expanded(
                        child: results.isEmpty
                            ? _empty()
                            : ListView.separated(
                                key: ValueKey((search.text, shelf, filter)),
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                itemCount: visible.length,
                                separatorBuilder: (_, i) =>
                                    const Divider(height: 1, color: _rule),
                                itemBuilder: (_, i) {
                                  final item = visible[i];
                                  if (item is _CountProduct) {
                                    return _productRow(
                                      item,
                                      grouped[item]!,
                                      wide,
                                    );
                                  }
                                  return _countRow(item as _StockLine, wide);
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  bool saving = false;
  Future<void> submitReport() async {
    if (saving || book.entries.isEmpty) return;
    final report = _CountReport(inventory, book, keys);
    if (report.rows.isEmpty) return;
    final snapshot = report.snapshot;
    final rows = report.rows;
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
    final report = _CountReport(inventory, book, keys);
    final entries = book.entries.entries.toList().reversed.toList();
    final n = entries.length;
    final changes = entries.where((e) => different(e.value.line)).length;
    final offline = entries.where((e) => local(e.value.line)).length;
    if (n == 0)
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.fact_check_outlined, size: 34, color: muted),
            const SizedBox(height: 10),
            const Text('Хянах тооллого алга.'),
            TextButton(
              onPressed: () => tabs.animateTo(0),
              child: const Text('Тооллого эхлүүлэх'),
            ),
          ],
        ),
      );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  children: [
                    Text(
                      'Бүх байршил · $n мөр',
                      style: const TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Таарсан · ${n - changes}',
                      style: const TextStyle(
                        color: _accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Зөрүүтэй · $changes',
                      style: TextStyle(
                        color: changes > 0 ? warningInk : muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (report.held.isNotEmpty || report.merged > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                  child: Text(
                    _joinFields([
                      if (report.held.isNotEmpty)
                        '${report.held.length} мөр ноорогт үлдэнэ',
                      if (report.merged > 0)
                        '${report.merged} лотын тавиуруудыг нэгтгэнэ',
                      if (offline == 0)
                        'Админд илгээх ${report.rows.length} мөр',
                    ]),
                    style: TextStyle(
                      color: report.held.isNotEmpty ? warningInk : aquaGlow,
                    ),
                  ),
                ),
              if (offline > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Text(
                    '$offline мөрийг зөвхөн CSV файлд хадгална. Админд илгээх ${report.rows.length} мөр байна.',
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
                    label: Text(
                      saving ? 'Хадгалж байна…' : 'Батлуулахаар илгээх',
                    ),
                    onPressed: saving || report.rows.isEmpty
                        ? null
                        : submitReport,
                  ),
                ],
              ),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.all(14),
          sliver: SliverList.builder(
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
                        '${l.product.name} · ${_countDescription(l)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      _countDate(l, reading: e.value.expiry),
                      if (report.held[l] case final reason?)
                        Text(
                          reason,
                          style: const TextStyle(
                            color: warningInk,
                            fontWeight: FontWeight.w600,
                          ),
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
                          color: different(l) ? warningInk : _accent,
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

  String get draftInfo => shelfFailed
      ? 'Тавиур ачаалагдсангүй. Агуулахын нийт үлдэгдэл харагдаж байна.'
      : book.invalidated > 0
      ? 'Үлдэгдэл өөрчлөгдсөн ${book.invalidated} мөрийг дахин тоолно уу.'
      : book.persistent
      ? 'Ноорог энэ төхөөрөмжид хадгалагдана.'
      : 'Ноорог энэ цонхонд түр хадгалагдана.';

  Widget _actions() => LayoutBuilder(
    builder: (context, space) {
      final wide = space.maxWidth >= 850;
      final actions = Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (wide)
            Expanded(
              child: Row(
                children: [
                  Icon(
                    book.invalidated > 0
                        ? Icons.info_outline_rounded
                        : Icons.save_outlined,
                    size: 17,
                    color: book.invalidated > 0 || shelfFailed
                        ? warningInk
                        : muted,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      draftInfo,
                      style: TextStyle(
                        color: book.invalidated > 0 || shelfFailed
                            ? warningInk
                            : muted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Flexible(
            fit: FlexFit.loose,
            flex: wide ? 0 : 1,
            child: TextButton.icon(
              icon: const Icon(Icons.shelves, size: 18),
              onPressed: saving
                  ? null
                  : () => hub.shelves(context, count: true),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Тавиурын тооллого'),
              ),
            ),
          ),
          if (wide) const SizedBox(width: 12),
          Flexible(
            fit: FlexFit.loose,
            flex: wide ? 0 : 1,
            child: TextButton.icon(
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              onPressed: saving ? null : request,
              style: TextButton.styleFrom(foregroundColor: aquaGlow),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Барааны хүсэлт'),
              ),
            ),
          ),
        ],
      );
      return Padding(
        padding: EdgeInsets.fromLTRB(wide ? 20 : 6, 5, wide ? 20 : 6, 0),
        child: Column(
          children: [
            if (!wide && (book.invalidated > 0 || shelfFailed))
              Text(
                draftInfo,
                style: const TextStyle(color: warningInk, fontSize: 12),
              ),
            actions,
          ],
        ),
      );
    },
  );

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
          child: Tooltip(message: draftInfo, child: const _SessionBadge()),
        ),
      ],
      bottom: TabBar(
        controller: tabs,
        unselectedLabelColor: muted,
        labelColor: _accent,
        indicatorColor: _accent,
        dividerColor: _rule,
        indicatorSize: TabBarIndicatorSize.tab,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        labelPadding: EdgeInsets.zero,
        tabs: [
          const Tab(text: 'Тоолох'),
          const Tab(text: 'Зөрүү хянах'),
          Tab(text: 'Хүсэлт (${book.requests.length})'),
        ],
      ),
    ),
    body: loadingShelves
        ? const Center(child: _BusyBar('Тавиурын үлдэгдэл ачаалж байна…'))
        : needsShelves
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Тавиурын мэдээлэл ирсэнгүй. Өмнөх тооллогын ноорог хадгалагдсан.',
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => loadingShelves = true);
                      _initialize();
                    },
                    child: const Text('Дахин оролдох'),
                  ),
                ],
              ),
            ),
          )
        : SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1216),
                child: Column(
                  children: [
                    if (showActions) _actions(),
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

String _countDescription(_StockLine l) {
  final invoice = _invoiceNumber(l.product.apiStock ?? const {});
  return [
    _CountCodes(l.product.apiStock ?? const {}).label(),
    if (_countVariant(l) case final variant when variant.isNotEmpty)
      'Хувилбар · $variant',
    l.lot,
    if (invoice.isNotEmpty) 'Нэхэмжлэх № $invoice',
    _countAddress(l),
    if (l.shelf.isNotEmpty) 'Систем ${_stockText(l.qty)} ш',
    if (l.product.reference != l.product.barcode) l.product.barcode,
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
  @override
  void initState() {
    super.initState();
    // A new physical reading replaces the existing one, even with a USB keypad.
    amount.selection = TextSelection(
      baseOffset: 0,
      extentOffset: amount.text.length,
    );
  }

  late String? expiry = widget.previous?.expiry ?? widget.line.expiry;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  void step(int delta) {
    final n = int.tryParse(amount.text) ?? 0;
    amount.text = delta == 0 ? '0' : (n + delta).clamp(0, 999999999).toString();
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
    title: Row(
      children: [
        Expanded(
          child: Text(
            widget.line.product.name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Хаах',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ],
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
          if (_countDescription(widget.line) case final details
              when details.isNotEmpty) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                details,
                style: const TextStyle(color: muted, fontSize: 14, height: 1.4),
              ),
            ),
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
                  onChanged: (_) {
                    if (error != null) setState(() => error = null);
                  },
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
          TextButton.icon(
            onPressed: () => step(0),
            icon: const Icon(Icons.exposure_zero_rounded, size: 18),
            label: const Text('Үлдэгдэлгүйг тэмдэглэх'),
          ),
          if (widget.line.expiry.isEmpty &&
              widget.line.variantExpiry.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _countDate(widget.line),
            ),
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
