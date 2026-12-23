part of '../main.dart';

const _accent = green;
const _softGreen = activeSurface;
const _navy = ink;
const _subtle = muted;
const _rule = lineColor;
const _panelShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
  side: BorderSide(color: lineColor),
);
const _heading = TextStyle(
  fontSize: 24,
  fontWeight: FontWeight.w700,
  color: ink,
  letterSpacing: -.5,
);

// A low-contrast coordinate grid stays behind the navigation and cards.
class _WorkspaceGrid extends CustomPainter {
  const _WorkspaceGrid();
  @override
  void paint(Canvas layer, Size size) {
    final bounds = Offset.zero & size;
    final tint = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width * .68, 0),
        math.max(size.width * .66, 480),
        const [Color(0x1358d8e1), Colors.transparent],
      );
    layer.drawRect(bounds, tint);
    final grid = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 490), const [
        Color(0x13186d86),
        Colors.transparent,
      ])
      ..strokeWidth = 1;
    final end = math.min(size.height, 490.0);
    for (double x = 16.5; x < size.width; x += 36) {
      layer.drawLine(Offset(x, 0), Offset(x, end), grid);
    }
    for (double y = 12.5; y < end; y += 36) {
      layer.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
  }

  @override
  bool shouldRepaint(_WorkspaceGrid oldDelegate) => false;
}

class _WarehouseBrand extends StatelessWidget {
  const _WarehouseBrand();
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [green, aquaGlow],
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x210078a2), blurRadius: 18),
          ],
          borderRadius: BorderRadius.circular(11),
        ),
        child: const Icon(Icons.layers_rounded, size: 27, color: deepSpace),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Oyudent',
                style: TextStyle(
                  fontSize: 23,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.8,
                  color: ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'WAREHOUSE',
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.15,
                  color: aquaGlow,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _DataLabel extends StatelessWidget {
  const _DataLabel();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: activeSurface,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      'API · Бодит',
      style: TextStyle(color: green, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

class _WarehouseLayout extends StatelessWidget {
  const _WarehouseLayout({
    required this.user,
    required this.selected,
    required this.entries,
    required this.onSelect,
    required this.onExit,
    required this.actions,
    required this.body,
    this.onCompare,
  });
  final String user;
  final int selected;
  final List<({String title, IconData icon})> entries;
  final ValueChanged<int> onSelect;
  final VoidCallback onExit;
  final VoidCallback? onCompare;
  final List<Widget> actions;
  final Widget body;

  Widget navigation(BuildContext context, {bool drawer = false}) {
    return SafeArea(
      child: Material(
        color: panelColor,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 22, 16, 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _WarehouseBrand(),
              ),
            ),
            const Divider(height: 1, color: lineColor),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (int i = 0; i < entries.length; i++) ...[
                    if (i == 0 || i == 4)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 22, 4, 9),
                        child: Text(
                          i == 0 ? 'ҮНДСЭН ЦЭС' : 'ХЯНАЛТ БА ТОХИРГОО',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            letterSpacing: 1.1,
                            color: muted,
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: ListTile(
                        minTileHeight: 46,
                        minLeadingWidth: 22,
                        horizontalTitleGap: 12,
                        selected: i == selected,
                        selectedTileColor: activeSurface,
                        selectedColor: green,
                        iconColor: muted,
                        textColor: ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                          side: BorderSide(
                            color: i == selected
                                ? green.withValues(alpha: .30)
                                : Colors.transparent,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        leading: Icon(entries[i].icon, size: 21),
                        title: Text(
                          entries[i].title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: i == selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        trailing: i == selected
                            ? Container(
                                width: 4,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: green,
                                  borderRadius: BorderRadius.circular(2),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x4000c6ad),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              )
                            : null,
                        onTap: () {
                          if (drawer) Navigator.pop(context);
                          onSelect(i);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: _rule),
            const _VersionButton(),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 8, 14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: _softGreen,
                    foregroundColor: _accent,
                    child: Text(
                      user.isEmpty ? 'O' : user.characters.first.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      user,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Гарах',
                    onPressed: () {
                      if (drawer) Navigator.pop(context);
                      onExit();
                    },
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: _subtle,
                      size: 19,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final compactNav = MediaQuery.sizeOf(context).width < 560;
    final visibleEntries = compactNav ? entries.take(5) : entries;
    final compare = narrow
        ? IconButton(
            key: const ValueKey('compare-branches'),
            icon: const Icon(
              Icons.compare_arrows_rounded,
              color: aquaGlow,
              size: 22,
            ),
            tooltip: 'Салбар харьцуулах',
            onPressed: onCompare,
          )
        : TextButton.icon(
            key: const ValueKey('compare-branches'),
            icon: const Icon(Icons.compare_arrows_rounded, size: 21),
            label: const Text('Салбар харьцуулах'),
            style: TextButton.styleFrom(
              foregroundColor: aquaGlow,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              side: const BorderSide(color: lineColor),
              backgroundColor: inputSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: onCompare,
          );
    final title = switch (entries[selected].title) {
      'Тойм' => 'Үлдэгдлийн тойм',
      'Агуулах' => 'Агуулах ба тавиур',
      'Орлого' => 'Нэхэмжлэх',
      'Хяналт' => 'Агуулахын хяналт',
      _ => entries[selected].title,
    };
    return Scaffold(
      backgroundColor: canvas,
      drawer: wide
          ? null
          : Drawer(
              child: Builder(builder: (ctx) => navigation(ctx, drawer: true)),
            ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide) ...[
              SizedBox(width: 228, child: navigation(context)),
              const VerticalDivider(width: 1, color: _rule),
            ],
            Expanded(
              child: CustomPaint(
                painter: const _WorkspaceGrid(),
                child: Column(
                  children: [
                    Container(
                      height: wide ? 82 : 62,
                      padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 4),
                      child: IconButtonTheme(
                        data: IconButtonThemeData(
                          style: IconButton.styleFrom(
                            visualDensity: compactNav
                                ? VisualDensity.compact
                                : VisualDensity.standard,
                          ),
                        ),
                        child: Row(
                          children: [
                            if (!wide)
                              Builder(
                                builder: (ctx) => IconButton(
                                  tooltip: 'Цэс',
                                  onPressed: () =>
                                      Scaffold.of(ctx).openDrawer(),
                                  icon: const Icon(Icons.menu_rounded),
                                ),
                              ),
                            if (wide) ...[
                              Container(
                                width: 4,
                                height: 25,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [aquaGlow, green],
                                  ),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Text(
                                wide ? title : entries[selected].title,
                                style: _heading.copyWith(
                                  fontSize: wide ? 24 : 17,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (onCompare != null) ...[
                              compare,
                              if (!narrow) const SizedBox(width: 8),
                            ],
                            ...actions,
                          ],
                        ),
                      ),
                    ),
                    Expanded(child: body),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : Builder(
              builder: (ctx) => NavigationBar(
                height: 64,
                selectedIndex: compactNav && selected >= 5 ? 5 : selected,
                onDestinationSelected: (index) {
                  if (compactNav && index == 5) {
                    Scaffold.of(ctx).openDrawer();
                  } else {
                    onSelect(index);
                  }
                },
                backgroundColor: panelColor,
                indicatorColor: activeSurface,
                surfaceTintColor: Colors.transparent,
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final current = states.contains(WidgetState.selected);
                  return TextStyle(
                    fontSize: 11,
                    color: current ? green : muted,
                    fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                  );
                }),
                destinations: [
                  for (final item in visibleEntries)
                    NavigationDestination(
                      icon: Icon(item.icon, color: muted),
                      selectedIcon: Icon(item.icon, color: green),
                      label: item.title == 'Туслах утга'
                          ? 'Туслах'
                          : item.title,
                    ),
                  if (compactNav)
                    const NavigationDestination(
                      icon: Icon(Icons.more_horiz, color: muted),
                      selectedIcon: Icon(Icons.more_horiz, color: green),
                      label: 'Бусад',
                    ),
                ],
              ),
            ),
    );
  }
}

enum _StockFilter {
  all('Нийт бүртгэл', Icons.inventory_2_outlined, _accent),
  low('Бага үлдэгдэл', Icons.trending_down_rounded, warningInk),
  soon('30 хоногт дуусах', Icons.event_outlined, violet),
  expired('Хугацаа хэтэрсэн', Icons.event_busy_outlined, errorInk),
  empty('Үлдэгдэлгүй', Icons.remove_shopping_cart_outlined, muted),
  missing('Лотгүй', Icons.label_off_outlined, muted);

  const _StockFilter(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

enum _StockSort {
  name('Нэрээр'),
  quantity('Тоо ширхгээр'),
  expiry('Хугацаагаар');

  const _StockSort(this.label);
  final String label;
}

class _StockLine {
  _StockLine(this.product) {
    final row = product.apiStock ?? const <String, dynamic>{};
    lot = _stockLot(row).trim();
    place = (row['warehouse_name'] ?? '').toString().trim();
    date = _warehouseExpiry(row);
    days = date == null ? null : _daysUntil(date!);
    variant =
        [
              row['variant_name'] ?? row['variantName'],
              row['color_name'],
              row['size_name'],
              row['unit_name'],
            ]
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toSet()
            .join(' · ');
  }
  final Product product;
  late final String lot, place, variant;
  String get shelf => product.apiStock?['shelf_label']?.toString() ?? '';
  late final String invoice = _invoiceNumber(product.apiStock ?? const {});
  String get address => [place, shelf].where((s) => s.isNotEmpty).join(' · ');
  late final DateTime? date;
  late final int? days;
  num get qty => product.oyudentStock;
  late final String expiry = date == null ? '' : _lotExpiry(product.apiStock);
  late final String variantExpiry = _variantExpiry(product.apiStock);
  String get displayExpiry => expiry.isNotEmpty || variantExpiry.isEmpty
      ? expiry
      : 'Хувилбар · $variantExpiry';
  bool matches(_StockFilter filter, int minimum) => switch (filter) {
    _StockFilter.all => true,
    _StockFilter.low => qty > 0 && qty <= minimum,
    _StockFilter.empty => qty <= 0,
    _StockFilter.soon => qty > 0 && days != null && days! >= 0 && days! <= 30,
    _StockFilter.expired => qty > 0 && days != null && days! < 0,
    _StockFilter.missing => qty > 0 && lot.isEmpty,
  };
  _StockFilter status(int minimum) {
    for (final f in const [
      _StockFilter.empty,
      _StockFilter.expired,
      _StockFilter.soon,
      _StockFilter.low,
      _StockFilter.missing,
    ]) {
      if (matches(f, minimum)) return f;
    }
    return _StockFilter.all;
  }

  late final search = [
    product.searchText,
    lot,
    place,
    variant,
  ].join(' ').toLowerCase();
}

String _branchCsvName(String kind, String location) {
  final name = location.replaceAll(RegExp(r'[^a-zA-Z0-9а-яА-ЯёЁӨөҮү_-]+'), '-');
  return '$kind-$name-${_opsDate(DateTime.now())}.csv';
}

String _csvField(String value) {
  // Spreadsheet programs can interpret untrusted names and codes as formulas.
  final safe = RegExp(r'^\s*[=+@-]').hasMatch(value) ? "'$value" : value;
  return '"${safe.replaceAll('"', '""')}"';
}

String _warehouseCsv(List<_StockLine> lines, String location) {
  final result = StringBuffer('\ufeff');
  void add(List<String> fields) =>
      result.write('${fields.map(_csvField).join(',')}\r\n');
  add([
    'Эх сурвалж',
    'Салбар',
    'Бараа',
    'Хувилбар',
    'SKU',
    'Баркод',
    'Агуулах',
    'Тавиур',
    'Лот',
    'Нэхэмжлэхийн дугаар',
    'Дуусах огноо',
    'Үлдэгдэл',
    'Барааны ID',
    'REF',
  ]);
  for (final l in lines) {
    add([
      'API',
      location,
      l.product.name,
      l.variant,
      l.product.reference,
      l.product.barcode,
      l.place,
      l.shelf,
      l.lot,
      l.invoice,
      l.expiry,
      _stockText(l.qty),
      _linkedId([
            l.product.apiStock?['product_id'],
            l.product.apiStock?['productId'],
          ]) ??
          '',
      _linkedId([
            for (final key in [
              'ref_number',
              'refNumber',
              'reference',
              'ref',
              'product_code',
              'productCode',
              'code',
            ])
              l.product.apiStock?[key],
          ]) ??
          '',
    ]);
  }
  return result.toString();
}

class _StockDashboard extends StatefulWidget {
  const _StockDashboard({
    super.key,
    required this.rows,
    required this.traceLot,
    required this.onCount,
    required this.location,
    required this.summary,
    required this.openInvoice,
  });
  final List<Product> rows;
  final ValueChanged<String> traceLot;
  final void Function(String query, bool missing) onCount;
  final String location;
  final Widget summary;
  final ValueChanged<_Row> openInvoice;
  @override
  State<_StockDashboard> createState() => _StockDashboardState();
}

class _StockDashboardState extends State<_StockDashboard> {
  final search = TextEditingController();
  final controller = ScrollController();
  bool descending = false;

  void changeResults(VoidCallback apply) {
    if (controller.hasClients) controller.jumpTo(0);
    setState(apply);
  }

  void resetFilters() => changeResults(() {
    search.clear();
    filter = _StockFilter.all;
    sort = _StockSort.name;
    descending = false;
    place = null;
    minimum = 5;
  });
  _StockFilter filter = _StockFilter.all;
  _StockSort sort = _StockSort.name;
  int minimum = 5;
  String? place;
  late List<_StockLine> rows;
  late List<String> places;
  void readRows() {
    rows = widget.rows.map(_StockLine.new).toList();
    places =
        rows.map((l) => l.place).where((s) => s.isNotEmpty).toSet().toList()
          ..sort();
    if (!places.contains(place)) place = null;
  }

  @override
  void initState() {
    super.initState();
    readRows();
  }

  @override
  void didUpdateWidget(_StockDashboard old) {
    super.didUpdateWidget(old);
    if (widget.rows != old.rows) readRows();
  }

  @override
  void dispose() {
    controller.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> export(List<_StockLine> visible) async {
    try {
      final csv = _warehouseCsv(visible, widget.location);
      await FilePicker.platform.saveFile(
        fileName: _branchCsvName('stock', widget.location),
        bytes: Uint8List.fromList(utf8.encode(csv)),
      );
    } catch (e) {
      if (mounted)
        _notice(context, 'CSV файл татаж чадсангүй. $e', failed: true);
    }
  }

  Future<void> options() async {
    var location = place;
    var limit = minimum;
    var order = sort;
    var status = filter;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Шүүлт ба эрэмбэ'),
          scrollable: true,
          insetPadding: const EdgeInsets.all(14),
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: location ?? '',
                  decoration: const InputDecoration(labelText: 'Байршил'),
                  items: [
                    for (final p in ['', ...places])
                      DropdownMenuItem(
                        value: p,
                        child: Text(
                          p.isEmpty ? 'Бүх байршил' : p,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => update(() => location = v == '' ? null : v),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<_StockFilter>(
                  isExpanded: true,
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Төлөв'),
                  items: [
                    for (final f in _StockFilter.values)
                      DropdownMenuItem(value: f, child: Text(f.label)),
                  ],
                  onChanged: (v) => update(() => status = v!),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: limit,
                  decoration: const InputDecoration(
                    labelText: 'Бага үлдэгдлийн босго',
                  ),
                  items: [
                    for (final n in [1, 3, 5, 10, 20, 50])
                      DropdownMenuItem(
                        value: n,
                        child: Text('$n ба түүнээс доош'),
                      ),
                  ],
                  onChanged: (v) => update(() => limit = v!),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<_StockSort>(
                  isExpanded: true,
                  initialValue: order,
                  decoration: const InputDecoration(labelText: 'Эрэмбэ'),
                  items: [
                    for (final s in _StockSort.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (v) => update(() => order = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Болих'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Хэрэглэх'),
            ),
          ],
        ),
      ),
    );
    if (mounted && ok == true)
      changeResults(() {
        if (order != sort) descending = false;
        place = location;
        minimum = limit;
        sort = order;
        filter = status;
      });
  }

  Widget metric(_StockFilter f, int count, bool compact) {
    final active = filter == f;
    final label = f == _StockFilter.low ? '${f.label} ≤ $minimum' : f.label;
    final number = Text(
      '$count',
      style: TextStyle(
        color: active ? f.color : ink,
        fontSize: compact ? 21 : 27,
        height: 1.08,
        fontWeight: FontWeight.w700,
        letterSpacing: -.45,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
      ),
    );
    final value = Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(fit: BoxFit.scaleDown, child: number),
    );
    final glyph = Container(
      width: compact ? 26 : 40,
      height: compact ? 26 : 40,
      decoration: BoxDecoration(
        border: Border.all(color: f.color.withValues(alpha: .22)),
        color: f.color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(compact ? 7 : 10),
      ),
      child: Icon(f.icon, color: f.color, size: compact ? 17 : 22),
    );
    final caption = Text(
      label,
      style: TextStyle(
        fontSize: compact ? 12 : 13,
        fontWeight: FontWeight.w500,
        color: active ? ink : muted,
      ),
    );
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: panelColor,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: active ? f.color : lineColor),
          borderRadius: BorderRadius.circular(11),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              changeResults(() => filter = active ? _StockFilter.all : f),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  f.color.withValues(alpha: active ? .14 : .04),
                  Colors.transparent,
                ],
              ),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 10 : 16,
              vertical: compact ? 9 : 15,
            ),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          glyph,
                          const SizedBox(width: 9),
                          Expanded(child: value),
                        ],
                      ),
                      const SizedBox(height: 4),
                      caption,
                    ],
                  )
                : Row(
                    children: [
                      glyph,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [value, const SizedBox(height: 4), caption],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  void details(_StockLine line) {
    final info = {
      'Хувилбар': line.variant,
      'SKU': line.product.reference,
      'Баркод': line.product.barcode,
      'Салбар': widget.location,
      'Байршил': line.address,
      'Лот': line.lot,
      'Нэхэмжлэх №': line.invoice,
      if (line.expiry.isEmpty && line.variantExpiry.isNotEmpty)
        'Хувилбарын дуусах огноо': line.variantExpiry
      else
        'Дуусах огноо': line.expiry,
      'Үлдэгдэл': _stockText(line.qty),
    };
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(line.product.name),
        content: SizedBox(
          width: 400,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _DataLabel(),
              for (final entry in info.entries)
                if (entry.value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            style: const TextStyle(color: muted),
                          ),
                        ),
                        Expanded(
                          child: SelectableText(
                            entry.value,
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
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
          if ((_orderInvoiceId(line.product.apiStock ?? {}) ?? '')
              .toString()
              .isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Нэхэмжлэх харах'),
              onPressed: () {
                Navigator.pop(ctx);
                widget.openInvoice(line.product.apiStock!);
              },
            ),
          if (line.lot.isNotEmpty)
            FilledButton.icon(
              icon: const Icon(Icons.manage_search),
              label: const Text('Лот мөрдөх'),
              onPressed: () {
                Navigator.pop(ctx);
                widget.traceLot(line.lot);
              },
            ),
        ],
      ),
    );
  }

  Future<void> scan() async {
    final code = await scanCameraCode();
    if (!mounted || code == null || code.trim().isEmpty) return;
    changeResults(() {
      search.text = code.trim();
      place = null;
      filter = _StockFilter.all;
    });
  }

  Widget toolbar(List<_StockLine> visible, bool compact, bool active) {
    final field = TextField(
      controller: search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => changeResults(() {}),
      onSubmitted: (_) {
        if (visible.length == 1) details(visible.single);
      },
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 13,
          horizontal: 12,
        ),
        hintText: compact
            ? 'Нэр, лот, нэхэмжлэх №'
            : 'Нэр, SKU, баркод, лот, нэхэмжлэхийн дугаар, байршил',
        hintStyle: const TextStyle(fontSize: 14, color: muted),
        fillColor: inputSurface,
        filled: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(9),
          borderSide: const BorderSide(color: _rule),
        ),
        prefixIcon: const Icon(Icons.search_rounded, size: 22, color: _subtle),
        suffixIcon: search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Хайлт арилгах',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () => changeResults(search.clear),
              ),
      ),
    );
    final countButton = FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: _softGreen,
        foregroundColor: _accent,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      icon: const Icon(Icons.fact_check_outlined, size: 19),
      label: const Text('Тоолох'),
      onPressed: () => widget.onCount(search.text.trim(), false),
    );
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: _navy,
      side: const BorderSide(color: _rule),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    );
    final scanStyle = FilledButton.styleFrom(
      backgroundColor: _accent,
      foregroundColor: deepSpace,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    );
    return ColoredBox(
      color: panelColor,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 10 : 18,
          compact ? 10 : 16,
          compact ? 10 : 18,
          compact ? 7 : 14,
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: field),
                if (!compact) ...[
                  const SizedBox(width: 12),
                  countButton,
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: buttonStyle,
                    onPressed: options,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Шүүлт'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: buttonStyle,
                    onPressed: visible.isEmpty ? null : () => export(visible),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('CSV'),
                  ),
                ],
                if (cameraScanAvailable) ...[
                  const SizedBox(width: 8),
                  if (compact)
                    IconButton.filled(
                      tooltip: 'Код уншуулах',
                      style: IconButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: deepSpace,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      onPressed: scan,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                    )
                  else
                    FilledButton.icon(
                      style: scanStyle,
                      onPressed: scan,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 19),
                      label: const Text('Код уншуулах'),
                    ),
                ],
              ],
            ),
            if (active)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        '${visible.length} мөр',
                        if (place != null) place,
                        if (filter != _StockFilter.all) filter.label,
                        if (compact && (sort != _StockSort.name || descending))
                          '${sort.label} ${descending ? "↓" : "↑"}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _subtle, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: resetFilters,
                    child: const Text('Цэвэрлэх'),
                  ),
                ],
              ),
            if (compact)
              Row(
                children: [
                  countButton,
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      active ? '' : '${visible.length} мөр',
                      style: const TextStyle(color: _subtle, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Шүүлт ба эрэмбэ',
                    onPressed: options,
                    icon: const Icon(Icons.tune_rounded, size: 21),
                  ),
                  IconButton(
                    tooltip: 'CSV татах',
                    onPressed: visible.isEmpty ? null : () => export(visible),
                    icon: const Icon(Icons.download_rounded, size: 21),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget columnTitle(String title, _StockSort field, {bool end = false}) {
    final selected = sort == field;
    return InkWell(
      onTap: () => changeResults(() {
        descending = selected && !descending;
        sort = field;
      }),
      child: Row(
        mainAxisAlignment: end
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Text(
              title,
              style: TextStyle(color: selected ? _accent : _subtle),
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            !selected
                ? Icons.unfold_more_rounded
                : descending
                ? Icons.arrow_downward_rounded
                : Icons.arrow_upward_rounded,
            size: 15,
            color: selected ? _accent : _subtle,
          ),
        ],
      ),
    );
  }

  Widget get tableHeader => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    decoration: const BoxDecoration(
      color: deepSpaceMid,
      border: Border.symmetric(horizontal: BorderSide(color: _rule)),
    ),
    child: DefaultTextStyle(
      style: const TextStyle(
        color: _subtle,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      child: Row(
        children: [
          Expanded(flex: 5, child: columnTitle('Бараа / SKU', _StockSort.name)),
          const Expanded(flex: 3, child: Text('Нэхэмжлэх №')),
          const Expanded(flex: 2, child: Text('Байршил')),
          const Expanded(flex: 2, child: Text('Лот')),
          Expanded(
            flex: 3,
            child: columnTitle('Дуусах огноо', _StockSort.expiry),
          ),
          const SizedBox(width: 144, child: Text('Төлөв')),
          SizedBox(
            width: 92,
            child: columnTitle('Үлдэгдэл', _StockSort.quantity, end: true),
          ),
          const SizedBox(width: 30),
        ],
      ),
    ),
  );

  Widget statusLabel(_StockLine l) {
    final f = l.status(minimum);
    final label = switch (f) {
      _StockFilter.all => 'Хэвийн',
      _StockFilter.soon =>
        l.days == 0 ? 'Өнөөдөр дуусна' : '${l.days} хоног үлдсэн',
      _StockFilter.expired => 'Хэтэрсэн',
      _ => f.label,
    };
    return Align(
      widthFactor: 1,
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: f.color.withValues(alpha: .09),
          border: Border.all(color: f.color.withValues(alpha: .17)),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              f == _StockFilter.all ? Icons.check_rounded : f.icon,
              size: 14,
              color: f.color,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: f.color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget invoiceCell(_StockLine line, {bool compact = false}) {
    final stock = line.product.apiStock;
    final linked = stock != null && (_orderInvoiceId(stock) ?? '').isNotEmpty;
    if (line.invoice.isEmpty)
      return Text(
        compact ? 'Нэхэмжлэх № —' : '—',
        style: const TextStyle(color: muted, fontSize: 12),
      );
    final value = Text(
      compact ? 'Нэхэмжлэх № ${line.invoice}' : '№ ${line.invoice}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 13,
        color: linked ? aquaGlow : ink,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tooltip(
        message: linked ? 'Нэхэмжлэх харах · ${line.invoice}' : line.invoice,
        child: linked
            ? InkWell(
                onTap: () => widget.openInvoice(stock),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: compact ? 5 : 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: value),
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.north_east_rounded,
                        size: 13,
                        color: aquaGlow,
                      ),
                    ],
                  ),
                ),
              )
            : value,
      ),
    );
  }

  Widget lineItem(_StockLine l, bool wide) {
    final low = l.matches(_StockFilter.low, minimum);
    final quantity = Align(
      alignment: Alignment.centerRight,
      widthFactor: 1,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _stockText(l.qty),
          textAlign: TextAlign.end,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: low ? _StockFilter.low.color : _navy,
            fontSize: 17,
            fontFeatures: const [ui.FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.product.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: _navy,
          ),
        ),
        if (!wide) invoiceCell(l, compact: true),
        if (l.product.reference.isNotEmpty || l.variant.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            [
              l.product.reference,
              l.variant,
            ].where((v) => v.isNotEmpty).join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: _subtle),
          ),
        ],
      ],
    );
    final description = Row(
      children: [
        if (l.product.imageUrl != null) ...[
          _ItemThumbnail(product: l.product),
          const SizedBox(width: 12),
        ],
        Expanded(child: name),
        const SizedBox(width: 8),
      ],
    );
    const arrow = SizedBox(
      width: 30,
      child: Align(
        alignment: Alignment.centerRight,
        child: Icon(Icons.chevron_right, size: 18, color: muted),
      ),
    );
    return InkWell(
      hoverColor: const Color(0x100086b0),
      onTap: () => details(l),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: wide ? 18 : 13,
          vertical: wide ? 12 : 14,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: lineColor)),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            color: ink,
            fontSize: 13.5,
            fontFeatures: [ui.FontFeature.tabularFigures()],
          ),
          child: wide
              ? Row(
                  children: [
                    Expanded(flex: 5, child: description),
                    Expanded(flex: 3, child: invoiceCell(l)),
                    Expanded(
                      flex: 2,
                      child: Text(
                        l.address.isEmpty ? '—' : l.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        l.lot.isEmpty ? '—' : l.lot,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        l.displayExpiry.isEmpty ? '—' : l.displayExpiry,
                        style: TextStyle(
                          color: l.matches(_StockFilter.expired, minimum)
                              ? errorInk
                              : l.matches(_StockFilter.soon, minimum)
                              ? violet
                              : ink,
                        ),
                      ),
                    ),
                    SizedBox(width: 144, child: statusLabel(l)),
                    SizedBox(width: 92, child: quantity),
                    arrow,
                  ],
                )
              : Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: description),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 90),
                          child: quantity,
                        ),
                        arrow,
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            [
                              l.address,
                              l.lot,
                              l.displayExpiry,
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: const TextStyle(
                              color: _subtle,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: statusLabel(l),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  int compareRows(_StockLine a, _StockLine b) {
    if (sort == _StockSort.expiry && (a.days == null) != (b.days == null))
      return a.days == null ? 1 : -1;
    final result = switch (sort) {
      _StockSort.name => a.product.name.compareTo(b.product.name),
      _StockSort.quantity => a.qty.compareTo(b.qty),
      _StockSort.expiry => (a.days ?? 0).compareTo(b.days ?? 0),
    };
    if (result == 0) return a.lot.compareTo(b.lot);
    return descending ? -result : result;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (ctx, box) {
      final compact = box.maxWidth < 760;
      final table = box.maxWidth >= 852;
      final padding = compact ? 12.0 : 24.0;
      final gap = compact ? 8.0 : 12.0;
      final columns = box.maxWidth < 680 ? 2 : 4;
      final width =
          (box.maxWidth - padding * 2 - gap * (columns - 1)) / columns;
      final terms = _searchTerms(search.text);
      final scoped = rows
          .where(
            (l) =>
                (place == null || l.place == place) &&
                terms.every(l.search.contains),
          )
          .toList();
      final visible = scoped.where((l) => l.matches(filter, minimum)).toList()
        ..sort(compareRows);
      final active =
          filter != _StockFilter.all ||
          (!table && (sort != _StockSort.name || descending)) ||
          minimum != 5 ||
          place != null ||
          terms.isNotEmpty;
      final metrics = Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final f in const [
            _StockFilter.all,
            _StockFilter.low,
            _StockFilter.soon,
            _StockFilter.expired,
          ])
            SizedBox(
              width: width,
              child: metric(
                f,
                scoped.where((l) => l.matches(f, minimum)).length,
                compact || width < 205,
              ),
            ),
        ],
      );
      return Padding(
        padding: EdgeInsets.fromLTRB(padding, 0, padding, compact ? 6 : 22),
        child: Column(
          children: [
            if (box.maxHeight > 320) ...[widget.summary, SizedBox(height: gap)],
            if (box.maxHeight > (columns == 2 ? 530 : 440)) ...[
              metrics,
              SizedBox(height: compact ? 10 : 14),
            ],
            Expanded(
              child: Material(
                color: panelColor,
                shape: _panelShape,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    toolbar(visible, compact, active),
                    if (table) tableHeader,
                    Expanded(
                      child: visible.isEmpty
                          ? Center(
                              child: SingleChildScrollView(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.search_off_rounded,
                                      color: _subtle,
                                      size: 32,
                                    ),
                                    const SizedBox(height: 8),
                                    const Text('Тохирох бараа олдсонгүй.'),
                                    if (terms.isNotEmpty &&
                                        !rows.any(
                                          (l) => terms.every(l.search.contains),
                                        ))
                                      TextButton.icon(
                                        icon: const Icon(
                                          Icons.add_a_photo_outlined,
                                        ),
                                        label: const Text('Барааны хүсэлт'),
                                        onPressed: () => widget.onCount(
                                          search.text.trim(),
                                          true,
                                        ),
                                      ),
                                    if (active)
                                      TextButton(
                                        onPressed: resetFilters,
                                        child: const Text('Шүүлт арилгах'),
                                      ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: controller,
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              itemCount: visible.length,
                              itemBuilder: (ctx, index) =>
                                  lineItem(visible[index], table),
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

// All stock boxes, labels and the scan plane use the same projection.
class _WarehouseIllustration extends CustomPainter {
  const _WarehouseIllustration();
  @override
  void paint(Canvas layer, Size size) {
    if (size.isEmpty) return;
    final scale = math.min(size.width / 520, size.height / 410);
    layer.save();
    layer.clipRect(Offset.zero & size);
    layer.translate(size.width / 2, size.height / 2);
    layer.scale(scale);
    const bounds = Rect.fromLTWH(-260, -205, 520, 410);
    final glow = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(0, -4),
        210,
        const [Color(0x2056ffe1), Color(0x0c22a7ee), Colors.transparent],
        const [0.0, .54, 1.0],
      );
    layer.drawRect(bounds, glow);
    Offset project(double x, double y, double z) =>
        Offset((x - y) * .84, (x + y) * .42 - z + 62);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fill = Paint();
    void line(List<Offset> points, Color color, [double width = 1]) {
      layer.drawPath(
        Path()..addPolygon(points, false),
        stroke
          ..color = color
          ..strokeWidth = width,
      );
    }

    void face(List<Offset> points, Color base, Color edge) {
      final path = Path()..addPolygon(points, true);
      layer.drawPath(path, fill..color = base);
      layer.drawPath(
        path,
        stroke
          ..color = edge
          ..strokeWidth = 1.2,
      );
    }

    // Fade the projection grid at the perimeter to avoid hard edges on the login panel.
    final grid = Paint()
      ..strokeWidth = 1
      ..shader = ui.Gradient.radial(const Offset(0, 46), 245, const [
        Color(0x44109db1),
        Colors.transparent,
      ]);
    for (int i = -9; i <= 9; i++) {
      final v = i * 32.0;
      layer.drawLine(project(-300, v, 0), project(300, v, 0), grid);
      layer.drawLine(project(v, -300, 0), project(v, 300, 0), grid);
    }
    for (final pair in [(-1, -1), (1, 1), (1, -1), (-1, 1)]) {
      final x = pair.$1 * 137.0, y = pair.$2 * 137.0;
      final corner = [
        project(x, y * .74, 0),
        project(x, y, 0),
        project(x * .74, y, 0),
      ];
      line(corner, green.withValues(alpha: .11), 8);
      line(corner, green, 2.1);
    }
    final platform = [
      project(-124, -124, 0),
      project(124, -124, 0),
      project(124, 124, 0),
      project(-124, 124, 0),
    ];
    face(platform, const Color(0xffd9e9fb), aquaGlow.withValues(alpha: .75));
    line(
      [
        platform[1],
        platform[2],
        platform[3],
      ].map((p) => p.translate(0, 6)).toList(),
      aquaGlow.withValues(alpha: .45),
      1.4,
    );

    void carton(
      double x,
      double y,
      double z,
      Color tint, {
      bool scanned = false,
    }) {
      const w = 109.0, h = 76.0;
      Offset p(double a, double b, double c) =>
          project(x + w * a, y + w * b, z + h * c);
      Color shade(double alpha) =>
          Color.alphaBlend(tint.withValues(alpha: alpha), panelColor);
      final rim = tint.withValues(alpha: .74);
      face([p(0, 1, 0), p(1, 1, 0), p(1, 1, 1), p(0, 1, 1)], shade(.21), rim);
      face([p(1, 0, 0), p(1, 1, 0), p(1, 1, 1), p(1, 0, 1)], shade(.35), rim);
      face([p(0, 0, 1), p(1, 0, 1), p(1, 1, 1), p(0, 1, 1)], shade(.08), rim);
      // Tamper tape turns down the near face above the shipping label.
      final tape = tint.withValues(alpha: .36);
      face(
        [p(.42, 0, 1), p(.58, 0, 1), p(.58, 1, 1), p(.42, 1, 1)],
        tape,
        tape,
      );
      face(
        [p(.42, 1, 1), p(.58, 1, 1), p(.58, 1, .8), p(.42, 1, .8)],
        tape,
        tape,
      );
      line([p(.5, 0, 1), p(.5, 1, 1), p(.5, 1, .8)], shade(.10), 1.4);
      face(
        [p(.12, 1, .17), p(.62, 1, .17), p(.62, 1, .51), p(.12, 1, .51)],
        tint,
        tint,
      );
      for (int i = 0; i < 12; i++) {
        final a = .17 + i * .036;
        line([p(a, 1, .23), p(a, 1, .44)], deepSpace, i % 4 == 0 ? 2.2 : 1.1);
      }
      for (int i = 0; i < 3; i++) {
        final b = .14 + i * .085;
        line([p(1, b, .18), p(1, b, .37)], rim, 2.3);
      }
      if (scanned) {
        final beam = [p(0, 1, .69), p(1, 1, .69), p(1, 0, .69)];
        line(beam, tint.withValues(alpha: .13), 13);
        line(beam, tint.withValues(alpha: .36), 5);
        line(beam, ink, 1.8);
        layer.drawCircle(beam[1], 3, fill..color = ink);
      }
    }

    carton(-115, -115, 0, aquaGlow);
    carton(-115, -115, 76, green);
    carton(-115, 6, 0, violet);
    carton(6, -115, 0, aquaGlow);
    carton(6, 6, 0, green, scanned: true);
    layer.restore();
  }

  @override
  bool shouldRepaint(_WarehouseIllustration oldDelegate) => false;
}

class _ItemThumbnail extends StatelessWidget {
  const _ItemThumbnail({required this.product});
  final Product product;
  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: deepSpaceMid,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: lineColor),
    ),
    child: Image.network(
      product.imageUrl!,
      fit: BoxFit.contain,
      errorBuilder: (_, error, stack) =>
          const Icon(Icons.inventory_2_outlined, color: _subtle),
    ),
  );
}
