part of '../main.dart';

class _ExampleReceipts extends StatefulWidget {
  const _ExampleReceipts({required this.example, required this.user});
  final _WarehouseExample example;
  final String user;

  @override
  State<_ExampleReceipts> createState() => _ExampleReceiptsState();
}

class _ExampleReceiptsState extends State<_ExampleReceipts> {
  Future<void> add() async {
    final lines = await Navigator.push<Map<_DemoLot, int>>(
      context,
      MaterialPageRoute(
        builder: (_) => _ExampleReceiptDraft(widget.example.lots),
      ),
    );
    if (!mounted || lines == null || lines.isEmpty) return;
    setState(() => widget.example.receive(lines, widget.user));
    _notice(context, 'Жишээ орлого хадгалагдлаа');
  }

  @override
  Widget build(BuildContext context) {
    final receipts = <String, List<_ExampleMove>>{};
    for (final move in widget.example.moves.reversed) {
      if (move.kind == 'Орлого') (receipts[move.doc] ??= []).add(move);
    }
    return Scaffold(
      appBar: _receiptAppBar('Орлого'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 12,
                  spacing: 12,
                  children: [
                    const Text(
                      'Орлогын баримт',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: add,
                      icon: const Icon(Icons.add),
                      label: const Text('Орлого нэмэх'),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'Зөвхөн жишээ агуулахын үлдэгдэл өөрчлөгдөнө. Хуудсыг дахин ачаалахад өөрчлөлт арилна.',
                    style: TextStyle(color: _subtle),
                  ),
                ),
                for (final receipt in receipts.entries)
                  Card(
                    shape: _panelShape,
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      key: ValueKey(receipt.key),
                      shape: const Border(),
                      title: Text(
                        receipt.key,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${_opsDate(receipt.value.first.time)} · ${receipt.value.first.actor}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '+${receipt.value.fold<int>(0, (sum, m) => sum + m.after - m.before)} ш',
                            style: const TextStyle(
                              color: _accent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Icon(Icons.expand_more),
                        ],
                      ),
                      children: [
                        for (final m in receipt.value)
                          ListTile(
                            title: Text(m.item.name),
                            subtitle: Text('${m.item.sku} · ${m.item.lot}'),
                            trailing: Text('${m.before} → ${m.after} ш'),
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
}

AppBar _receiptAppBar(String title) => AppBar(
  title: Text(title),
  actions: const [
    Padding(padding: EdgeInsets.only(right: 14), child: _DataLabel(demo: true)),
  ],
);

class _ExampleReceiptDraft extends StatefulWidget {
  const _ExampleReceiptDraft(this.lots);
  final List<_DemoLot> lots;
  @override
  State<_ExampleReceiptDraft> createState() => _ExampleReceiptDraftState();
}

class _ExampleReceiptDraftState extends State<_ExampleReceiptDraft> {
  final search = TextEditingController();
  late final fields = {
    for (final lot in widget.lots) lot: TextEditingController(),
  };
  bool reviewing = false;
  @override
  void dispose() {
    search.dispose();
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  int? amount(_DemoLot lot) {
    final raw = fields[lot]!.text.trim();
    if (raw.isEmpty) return 0;
    final n = int.tryParse(raw);
    return n != null && n > 0 && n <= 999999 ? n : null;
  }

  Future<void> scan() async {
    final code = await scanCameraCode();
    if (!mounted || code == null) return;
    setState(() => search.text = code);
  }

  @override
  Widget build(BuildContext context) {
    final lines = <_DemoLot, int>{};
    bool invalid = false;
    for (final lot in widget.lots) {
      final n = amount(lot);
      if (n == null) {
        invalid = true;
      } else if (n > 0) {
        lines[lot] = n;
      }
    }
    final total = lines.values.fold<int>(0, (a, b) => a + b);
    final query = search.text.trim().toLowerCase();
    final matches = widget.lots.where(
      (l) => [
        l.name,
        l.sku,
        l.lot,
        l.shelf,
      ].join(' ').toLowerCase().contains(query),
    );
    return Scaffold(
      appBar: _receiptAppBar(reviewing ? 'Орлого шалгах' : 'Орлого нэмэх'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                if (!reviewing)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Бараа, SKU, лот хайх',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: search.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Хайлт арилгах',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(search.clear),
                              )
                            : cameraScanAvailable
                            ? IconButton(
                                tooltip: 'Камераар уншуулах',
                                icon: const Icon(Icons.qr_code_scanner),
                                onPressed: scan,
                              )
                            : null,
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    key: ValueKey(reviewing),
                    padding: const EdgeInsets.all(12),
                    children: [
                      if (!reviewing && matches.isEmpty)
                        const ListTile(title: Text('Бараа олдсонгүй')),
                      for (final lot in reviewing ? lines.keys : matches)
                        Card(
                          shape: _panelShape,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        lot.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        '${lot.sku} · ${lot.lot}',
                                        style: const TextStyle(color: _subtle),
                                      ),
                                      Text(
                                        '${lot.shelf} · ${_opsDate(lot.expiry)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: _subtle,
                                        ),
                                      ),
                                      if (_daysUntil(lot.expiry) < 0)
                                        const Text(
                                          'Хугацаа хэтэрсэн',
                                          style: TextStyle(color: errorInk),
                                        )
                                      else
                                        Text(
                                          'Үлдэгдэл ${lot.quantity} → ${lot.quantity + (lines[lot] ?? 0)} ш',
                                          style: const TextStyle(
                                            color: _accent,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (reviewing)
                                  Text(
                                    '+${lines[lot]} ш',
                                    style: const TextStyle(
                                      color: _accent,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                else if (_daysUntil(lot.expiry) >= 0)
                                  SizedBox(
                                    width: 90,
                                    child: TextField(
                                      key: ValueKey(lot.lot),
                                      controller: fields[lot],
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => setState(() {}),
                                      decoration: InputDecoration(
                                        labelText: 'Тоо',
                                        hintText: '0',
                                        errorText: amount(lot) == null
                                            ? '1–999999'
                                            : null,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        invalid
                            ? 'Тоо ширхгийг засна уу'
                            : '${lines.length} мөр · $total ш',
                        style: TextStyle(
                          color: invalid ? errorInk : _navy,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (reviewing)
                        TextButton(
                          onPressed: () => setState(() => reviewing = false),
                          child: const Text('Засах'),
                        ),
                      FilledButton(
                        onPressed: invalid || lines.isEmpty
                            ? null
                            : () {
                                FocusScope.of(context).unfocus();
                                if (reviewing) {
                                  Navigator.pop(context, lines);
                                } else {
                                  setState(() => reviewing = true);
                                }
                              },
                        child: Text(reviewing ? 'Орлого хадгалах' : 'Шалгах'),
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
}
