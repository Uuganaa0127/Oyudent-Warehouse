part of '../main.dart';

enum _WarehouseTool {
  count('Тооллого', Icons.fact_check_outlined),
  expiry('Хугацааны хяналт', Icons.event_outlined),
  history('Барааны хөдөлгөөн', Icons.receipt_long_outlined),
  shelf('Тавиурын байршил', Icons.qr_code_2),
  reorder('Нөхөн захиалга', Icons.shopping_cart_outlined),
  trace('Цувралын мөрдөлт', Icons.manage_search);

  const _WarehouseTool(this.title, this.icon);
  final String title;
  final IconData icon;
  bool get readsApi =>
      this == expiry ||
      this == trace ||
      this == shelf ||
      this == count ||
      this == history;
}

const _exampleLabel = 'ЖИШЭЭ';

class _WarehousePreview extends StatefulWidget {
  const _WarehousePreview();
  @override
  State<_WarehousePreview> createState() => _WarehousePreviewState();
}

class _WarehousePreviewState extends State<_WarehousePreview> {
  final example = _WarehouseExample();
  late final hub = _OperationsHub(
    example: example,
    userName: 'Жишээ хэрэглэгч',
  );
  Future<void> openTool(int index) async {
    if (index == 0) return;
    if (index == 1) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              _ExampleReceipts(example: example, user: hub.userName),
        ),
      );
    } else {
      await hub.open(context, _WarehouseTool.values[index - 2]);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => _WarehouseLayout(
    user: hub.userName,
    selected: 0,
    demo: true,
    entries: [
      (title: 'Тойм', icon: Icons.dashboard_outlined),
      (title: 'Орлого', icon: Icons.move_to_inbox_outlined),
      for (final tool in _WarehouseTool.values)
        (title: tool.title, icon: tool.icon),
    ],
    onSelect: openTool,
    onExit: () {
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop();
      } else {
        nav.pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginPage()),
        );
      }
    },
    actions: const [_DataLabel(demo: true), SizedBox(width: 12)],
    body: _StockDashboard(
      rows: [for (final lot in example.lots) Product.fromApi(lot.row)],
      location: 'Жишээ салбар',
      traceLot: (code) => hub.open(context, _WarehouseTool.trace, lot: code),
      demo: true,
    ),
  );
}

class _OperationsHub extends StatelessWidget {
  const _OperationsHub({
    super.key,
    required this.example,
    required this.userName,
    this.api,
    this.refresh,
    this.stock = const [],
    this.branches = const [],
    this.branchId = '',
  });
  final _WarehouseExample example;
  final String userName, branchId;
  final VoidCallback? refresh;
  final OyudentApi? api;
  final List<Map<String, dynamic>> stock, branches;

  Future<void> open(
    BuildContext context,
    _WarehouseTool tool, {
    String? lot,
  }) async {
    if (api != null &&
        [
          _WarehouseTool.shelf,
          _WarehouseTool.count,
          _WarehouseTool.history,
        ].contains(tool)) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => ShelfPage(
            api: api!,
            branch: branchId,
            count: tool == _WarehouseTool.count,
            history: tool == _WarehouseTool.history,
          ),
        ),
      );
      if (context.mounted) refresh?.call();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _OperationPage(tool: tool, hub: this, initialLot: lot),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 1040
          ? 3
          : box.maxWidth >= 670
          ? 2
          : 1;
      final width = (box.maxWidth - 40 - 12 * (columns - 1)) / columns;
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.visibility_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const _WarehousePreview()),
                ),
                label: const Text('Бүх жишээг үзэх'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final tool in _WarehouseTool.values)
                SizedBox(
                  width: width,
                  child: Material(
                    color: Colors.white,
                    shape: _panelShape,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => open(context, tool),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(tool.icon, color: green, size: 26),
                                const Spacer(),
                                _DataLabel(demo: !tool.readsApi),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tool.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                  color: muted,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _OperationPage extends StatefulWidget {
  const _OperationPage({
    required this.tool,
    required this.hub,
    this.initialLot,
  });
  final String? initialLot;
  final _WarehouseTool tool;
  final _OperationsHub hub;
  @override
  State<_OperationPage> createState() => _OperationPageState();
}

class _OperationPageState extends State<_OperationPage> {
  final search = TextEditingController();
  final amount = TextEditingController();
  String query = '', shelf = '', message = '';
  _DemoLot? selected;
  bool review = false;
  int window = 30;
  _WarehouseExample get example => widget.hub.example;
  bool get live => widget.tool.readsApi && widget.hub.api != null;
  @override
  void dispose() {
    search.dispose();
    amount.dispose();
    super.dispose();
  }

  void updateQuery(String value) => setState(() {
    query = value.trim().toLowerCase();
    selected = null;
    message = '';
  });
  Widget searchBox(String label) => TextField(
    controller: search,
    onChanged: updateQuery,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: cameraScanAvailable
          ? IconButton(
              tooltip: 'Камераар уншуулах',
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () async {
                final code = await scanCameraCode();
                if (!mounted || code == null) return;
                search.text = code;
                updateQuery(code);
              },
            )
          : null,
    ),
  );
  Iterable<_DemoLot> get matches => example.lots.where(
    (l) =>
        [
          l.name,
          l.sku,
          l.lot,
          l.shelf,
        ].join(' ').toLowerCase().contains(query) &&
        (shelf.isEmpty || l.shelf == shelf),
  );
  Widget shelfFilter() => DropdownButtonFormField<String>(
    initialValue: shelf,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Тавиур'),
    items: [
      for (final s in ['', ..._WarehouseExample.shelves])
        DropdownMenuItem(value: s, child: Text(s.isEmpty ? 'Бүх тавиур' : s)),
    ],
    onChanged: (v) => setState(() {
      shelf = v ?? '';
      selected = null;
    }),
  );
  Widget record(
    String title,
    String detail, {
    Widget? action,
    VoidCallback? onTap,
  }) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: _navy,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          detail,
          style: const TextStyle(fontSize: 13, color: _subtle, height: 1.5),
        ),
      ),
      trailing: action,
      onTap: onTap,
    ),
  );

  List<Widget> count() => [
    Wrap(
      spacing: 8,
      children: [
        for (final mode in [false, true])
          ChoiceChip(
            label: Text(mode ? 'Зөрүү хянах' : 'Тоо оруулах'),
            selected: review == mode,
            onSelected: (_) => setState(() {
              review = mode;
              message = '';
            }),
          ),
      ],
    ),
    if (!review) ...[
      shelfFilter(),
      searchBox('Бараа, SKU эсвэл лот уншуулах'),
      if (selected != null) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                '${selected!.name} · ${selected!.shelf}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                selected = null;
                message = '';
                amount.clear();
              }),
              child: const Text('Солих'),
            ),
          ],
        ),
        TextField(
          controller: amount,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'Тоолсон тоо · ${selected!.lot}',
          ),
        ),
        FilledButton(
          onPressed: () {
            final value = int.tryParse(amount.text.trim());
            if (value == null || value < 0) {
              setState(() => message = 'Тэг эсвэл эерэг бүхэл тоо оруулна уу.');
              return;
            }
            if (example.counts.any((c) => c.pending && c.item == selected)) {
              setState(
                () => message = 'Энэ лотын өмнөх тооллогыг эхлээд хянана уу.',
              );
              return;
            }
            setState(() {
              example.counts.add(
                _CountRecord(selected!, value, widget.hub.userName),
              );
              selected = null;
              amount.clear();
              review = true;
              message = 'Тооллогыг хяналтад илгээлээ.';
            });
          },
          child: const Text('Хяналтад илгээх'),
        ),
      ],
      if (selected == null)
        for (final l in matches)
          record(
            l.name,
            '${l.sku} · ${l.lot} · ${l.shelf}',
            action: const Icon(Icons.chevron_right_rounded, color: _subtle),
            onTap: () => setState(() {
              selected = l;
              amount.clear();
              message = '';
            }),
          ),
      if (matches.isEmpty) const Text('Бараа олдсонгүй.'),
    ] else ...[
      if (example.counts.isEmpty) const Text('Хянах тооллого алга.'),
      for (final c in example.counts.reversed)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${c.item.name} · ${c.item.lot}'),
                Text(
                  'Систем ${c.expected} · Тоолсон ${c.counted} · Зөрүү ${c.counted - c.expected}',
                ),
                Text('${c.worker} · ${c.status}'),
                if (c.pending)
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () =>
                            setState(() => c.status = 'Дахин тоолно'),
                        child: const Text('Дахин тоолох'),
                      ),
                      FilledButton.tonal(
                        onPressed: () => setState(
                          () => example.approve(c, widget.hub.userName),
                        ),
                        child: const Text('Жишээг батлах'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
    ],
    if (message.isNotEmpty) Text(message),
  ];

  List<Widget> history() => [
    searchBox('Бараа, лот эсвэл баримт хайх'),
    for (final m in example.moves.reversed.where(
      (m) => [
        m.item.name,
        m.item.sku,
        m.item.lot,
        m.doc,
        m.kind,
      ].join(' ').toLowerCase().contains(query),
    ))
      record(
        '${m.kind} · ${m.item.name}',
        '${m.doc} · ${m.item.lot}\n${_opsDate(m.time)} · ${m.before} → ${m.after} ш',
        action: const Icon(Icons.chevron_right),
        onTap: () => showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(m.doc),
            content: Text(
              '$_exampleLabel\n${m.kind} · ${m.actor}\n${m.item.name} · ${m.item.lot}\nӨмнө ${m.before} · Дараа ${m.after}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Хаах'),
              ),
            ],
          ),
        ),
      ),
  ];

  Future<void> assign(_DemoLot l) async {
    final target = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Жишээ тавиур сонгох'),
        children: [
          if (cameraScanAvailable)
            SimpleDialogOption(
              child: const Text('Тавиурын QR уншуулах'),
              onPressed: () async {
                final code = await scanCameraCode();
                if (ctx.mounted && code != null)
                  Navigator.pop(ctx, code.trim());
              },
            ),
          for (final s in _WarehouseExample.shelves)
            SimpleDialogOption(
              child: Text(s),
              onPressed: () => Navigator.pop(ctx, s),
            ),
        ],
      ),
    );
    if (!mounted || target == null) return;
    setState(() {
      if (!_WarehouseExample.shelves.contains(target)) {
        message = 'Тавиурын код бүртгэлгүй байна.';
        return;
      }
      l.shelf = target;
      message = '${l.lot} → $target';
    });
  }

  List<Widget> shelves() => [
    if (message.isNotEmpty) Text(message),
    searchBox('Тавиурын QR, бараа эсвэл лот'),
    shelfFilter(),
    if (shelf.isNotEmpty)
      Row(
        children: [
          Image.asset(
            'assets/warehouse_labels/$shelf.png',
            width: 100,
            height: 100,
            semanticLabel: 'Тавиурын QR $shelf',
          ),
          Text(shelf),
        ],
      ),
    for (final l in matches)
      record(
        l.name,
        '${l.shelf} · ${l.lot} · ${l.quantity} ш',
        action: IconButton(
          tooltip: 'Тавиур оноох',
          icon: const Icon(Icons.edit_location_alt_outlined),
          onPressed: () => assign(l),
        ),
      ),
    if (matches.isEmpty) const Text('Тохирох бараа алга.'),
  ];
  List<Widget> reorder() => [
    const ExpansionTile(
      title: Text(
        'Захиалах тоог хэрхэн тооцсон бэ?',
        style: TextStyle(fontSize: 14),
      ),
      childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        Text(
          'Өдрийн хэрэглээг нийлүүлэх хоногоор үржүүлж, нөөцийг нэмнэ. Үүнээс ашиглах боломжтой үлдэгдэл болон замд буй тоог хасна.',
        ),
      ],
    ),
    for (final entry in _WarehouseExample.planning.entries) ...[
      Builder(
        builder: (_) {
          final sku = entry.key, plan = entry.value;
          final lots = example.lots.where((l) => l.sku == sku);
          final available = lots
              .where((l) => _daysUntil(l.expiry) >= 0)
              .fold(0, (n, l) => n + l.quantity);
          final qty = math.max(
            0,
            plan.daily * plan.days + plan.buffer - available - plan.ordered,
          );
          return record(
            '${lots.first.name} · ${qty == 0 ? 'Нөөц хүрэлцэнэ' : '$qty ш захиалах'}',
            '$sku · Ашиглах $available · Замд ${plan.ordered}\nӨдөрт ${plan.daily} ш · ${plan.days} хоног · Нөөц ${plan.buffer}',
          );
        },
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    final branch = widget.hub.branches
        .where((b) => '${b['id']}' == widget.hub.branchId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(
          tool.title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: _navy,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: _DataLabel(demo: !live),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Row(
                    children: [
                      Icon(
                        live
                            ? Icons.storefront_outlined
                            : Icons.info_outline_rounded,
                        size: 16,
                        color: _subtle,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          live
                              ? tool == _WarehouseTool.trace
                                    ? 'Танд хуваарилсан бүх салбар'
                                    : '${branch?['name'] ?? widget.hub.branchId}'
                              : 'Жишээ өгөгдөл зөвхөн энэ удаагийн туршилтад хадгалагдана.',
                          style: const TextStyle(fontSize: 12, color: _subtle),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: tool == _WarehouseTool.trace
                      ? _TraceView(
                          hub: widget.hub,
                          initialLot: widget.initialLot,
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final child in switch (tool) {
                              _WarehouseTool.count => count(),
                              _WarehouseTool.history => history(),
                              _WarehouseTool.shelf => shelves(),
                              _WarehouseTool.reorder => reorder(),
                              _WarehouseTool.expiry => _expiryWidgets(
                                live
                                    ? widget.hub.stock
                                    : example.lots.map((l) => l.row).toList(),
                                window,
                                (v) => setState(() => window = v),
                              ),
                              _WarehouseTool.trace => <Widget>[],
                            })
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: child,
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
