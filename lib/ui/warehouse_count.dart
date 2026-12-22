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
  late final List<_StockLine> lines;
  late final List<String> shelves;
  String shelf = '';
  @override
  void initState() {
    super.initState();
    // Zero-stock catalogue placeholders have no lot against which to post a delta.
    lines = hub.stock
        .where(
          (r) =>
              (r['stock_id'] ?? r['id']) != null &&
              r['in_invoice_id'] != '00000000-0000-0000-0000-000000000000',
        )
        .map((r) => _StockLine(Product.fromApi(r)))
        .toList();
    final occurrences = <String, int>{};
    for (final l in lines) {
      final row = l.product.apiStock;
      final id = jsonEncode([
        row?['product_id'],
        row?['id'],
        row?['variant_id'] ?? row?['product_variant_id'],
        row?['warehouse_id'],
        row?['in_invoice_id'],
        l.product.name,
        l.product.reference,
        l.variant,
        l.place,
        l.lot,
        l.expiry,
      ]);
      final n = occurrences.update(id, (n) => n + 1, ifAbsent: () => 1);
      keys[l] = '$id#$n';
    }
    book.restore(keys);
    shelves =
        lines.map((l) => l.place).where((s) => s.isNotEmpty).toSet().toList()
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
      builder: (_) => _CountQuantity(line: l, previous: book.entries[keys[l]]),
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
              (shelf.isEmpty || l.place == shelf) &&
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
        l.place,
        _stockText(l.qty),
        '${e.value}',
        _stockText(e.value - l.qty),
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
    bool counted(_StockLine l) => book.entries.containsKey(keys[l]);
    final scoped = shelf.isEmpty ? lines : lines.where((l) => l.place == shelf);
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
                        hintText: 'Нэр, SKU, баркод, лот',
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
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.add_a_photo_outlined, size: 19),
                  label: const Text('Барааны хүсэлт'),
                  onPressed: request,
                ),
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
                  key: ValueKey((search.text, shelf)),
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
                        subtitle: Text(
                          _countDescription(
                            l,
                            expiry: book.entries[keys[l]]?.expiry,
                          ),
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
    final snapshot = Map.of(book.entries);
    final rows = [
      for (final e in snapshot.entries)
        <String, dynamic>{
          'stock_id':
              e.value.line.product.apiStock?['stock_id'] ??
              e.value.line.product.apiStock?['id'],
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
    if (n == 0) return const Center(child: Text('Хянах тооллого алга.'));
    return Column(
      children: [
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
              onPressed: saving ? null : submitReport,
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
      title: const Text('Тооллого'),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Text(
                  '${hub.location} · ${book.persistent ? "Ноорог энэ төхөөрөмжид хадгалагдана." : "Тооллого зөвхөн энэ цонхонд түр хадгалагдана."} Баталсны дараа үлдэгдэл засагдана.'
                  '${book.invalidated > 0 ? " Үлдэгдэл өөрчлөгдсөн ${book.invalidated} мөрийг дахин тоолно уу." : ""}',
                  style: const TextStyle(color: _subtle, fontSize: 12),
                ),
              ),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                TextButton.icon(
                  icon: const Icon(Icons.shelves),
                  onPressed: saving
                      ? null
                      : () => hub.shelves(context, count: true),
                  label: const Text('Тавиурын тооллого'),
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
}) {
  final invoice = _invoiceNumber(l.product.apiStock ?? const {});
  return [
    l.product.reference,
    l.variant,
    l.lot,
    if (invoice.isNotEmpty) 'Нэхэмжлэх № $invoice',
    l.address,
    if (l.product.reference.isEmpty) l.product.barcode,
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
  const _CountQuantity({required this.line, this.previous});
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
