part of '../main.dart';

const _accent = Color(0xff00785f);
const _softGreen = Color(0xffe1f6ee);
const _navy = Color(0xff162739);
const _subtle = Color(0xff526277);
const _rule = Color(0xffe0e6ec);
const _railColor = Color(0xff103936);
const _panelShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(16)),
  side: BorderSide(color: Color(0xffdfe7e7)),
);
const _heading = TextStyle(
  fontSize: 25,
  fontWeight: FontWeight.w700,
  color: ink,
  letterSpacing: -.65,
);

class _WarehouseBrand extends StatelessWidget {
  const _WarehouseBrand({this.dark = false});
  final bool dark;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: dark ? const Color(0xffa3ebc5) : _accent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(
          Icons.layers_rounded,
          size: 23,
          color: dark ? _railColor : Colors.white,
        ),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Oyudent',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -.8,
              color: dark ? Colors.white : ink,
            ),
          ),
        ),
      ),
    ],
  );
}

class _DataLabel extends StatelessWidget {
  const _DataLabel({required this.demo});
  final bool demo;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: demo ? warningSurface : activeSurface,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      demo ? _exampleLabel : 'API · Бодит',
      style: TextStyle(
        color: demo ? warningInk : green,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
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
    this.demo = false,
  });
  final String user;
  final int selected;
  final List<({String title, IconData icon})> entries;
  final ValueChanged<int> onSelect;
  final VoidCallback onExit;
  final List<Widget> actions;
  final Widget body;
  final bool demo;

  Widget navigation(BuildContext context, {bool drawer = false}) {
    return SafeArea(
      child: Material(
        color: Colors.white,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(23, 24, 16, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _WarehouseBrand(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (int i = 0; i < entries.length; i++) ...[
                    if (i == 0 || i == 3)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 22, 4, 9),
                        child: Text(
                          i == 0
                              ? 'АГУУЛАХ'
                              : demo
                              ? 'УДИРДЛАГА'
                              : 'ХЯНАЛТ БА ТОХИРГОО',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            letterSpacing: 1.1,
                            color: Color(0xff71808e),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: ListTile(
                        minTileHeight: 46,
                        minLeadingWidth: 20,
                        horizontalTitleGap: 12,
                        selected: i == selected,
                        selectedTileColor: _softGreen,
                        selectedColor: _accent,
                        iconColor: _subtle,
                        textColor: _subtle,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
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
                    tooltip: demo ? 'Жишээнээс гарах' : 'Гарах',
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
    final title = switch (entries[selected].title) {
      'Тойм' => 'Үлдэгдлийн тойм',
      'Орлого' => 'Орлогын баримт',
      'Хяналт' => 'Агуулахын хяналт',
      _ => entries[selected].title,
    };
    return Scaffold(
      backgroundColor: const Color(0xfff5f7fa),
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
              child: Column(
                children: [
                  Container(
                    height: wide ? 80 : 60,
                    padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 5),
                    child: Row(
                      children: [
                        if (!wide)
                          Builder(
                            builder: (ctx) => IconButton(
                              tooltip: 'Цэс',
                              onPressed: () => Scaffold.of(ctx).openDrawer(),
                              icon: const Icon(Icons.menu_rounded),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            wide
                                ? title
                                : demo
                                ? 'Агуулах'
                                : entries[selected].title,
                            style: _heading.copyWith(fontSize: wide ? 26 : 17),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!demo && wide)
                          const Padding(
                            padding: EdgeInsets.only(right: 10),
                            child: Icon(
                              Icons.storefront_outlined,
                              size: 20,
                              color: _accent,
                            ),
                          ),
                        ...actions,
                        if (demo)
                          TextButton.icon(
                            onPressed: onExit,
                            style: TextButton.styleFrom(
                              foregroundColor: _accent,
                            ),
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: Text(
                              Navigator.canPop(context) ? 'Буцах' : 'Нэвтрэх',
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide || demo
          ? null
          : NavigationBar(
              height: 64,
              selectedIndex: selected,
              onDestinationSelected: onSelect,
              backgroundColor: Colors.white,
              indicatorColor: _softGreen,
              labelTextStyle: const WidgetStatePropertyAll(
                TextStyle(fontSize: 11),
              ),
              destinations: [
                for (final item in entries)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    label: item.title == 'Туслах утга' ? 'Туслах' : item.title,
                  ),
              ],
            ),
    );
  }
}

enum _StockFilter {
  all('Нийт бүртгэл', Icons.inventory_2_outlined, _accent),
  low('Бага үлдэгдэл', Icons.trending_down_rounded, Color(0xffac620a)),
  soon('30 хоногт дуусах', Icons.event_outlined, Color(0xff6652aa)),
  expired('Хугацаа хэтэрсэн', Icons.event_busy_outlined, Color(0xffbd3548)),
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
    variant = [
      row['color_name'],
      row['size_name'],
      row['unit_name'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
  }
  final Product product;
  late final String lot, place, variant;
  String get shelf => product.apiStock?['shelf_label']?.toString() ?? '';
  String get address => [place, shelf].where((s) => s.isNotEmpty).join(' · ');
  late final DateTime? date;
  late final int? days;
  num get qty => product.oyudentStock;
  String get expiry => date == null ? '' : _lotExpiry(product.apiStock);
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

String _warehouseCsv(List<_StockLine> lines, String location, bool demo) {
  String escape(String value) {
    // Spreadsheet programs can interpret untrusted names and codes as formulas.
    final safe = RegExp(r'^\s*[=+@-]').hasMatch(value) ? "'$value" : value;
    return '"${safe.replaceAll('"', '""')}"';
  }

  final result = StringBuffer('\ufeff');
  void add(List<String> fields) =>
      result.write('${fields.map(escape).join(',')}\r\n');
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
    'Дуусах огноо',
    'Үлдэгдэл',
  ]);
  for (final l in lines) {
    add([
      demo ? _exampleLabel : 'API',
      location,
      l.product.name,
      l.variant,
      l.product.reference,
      l.product.barcode,
      l.place,
      l.shelf,
      l.lot,
      l.expiry,
      _stockText(l.qty),
    ]);
  }
  return result.toString();
}

class _StockDashboard extends StatefulWidget {
  const _StockDashboard({
    super.key,
    required this.rows,
    required this.traceLot,
    required this.location,
    required this.demo,
  });
  final List<Product> rows;
  final ValueChanged<String> traceLot;
  final String location;
  final bool demo;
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
      final csv = _warehouseCsv(visible, widget.location, widget.demo);
      await FilePicker.platform.saveFile(
        fileName:
            'oyudent-${widget.demo ? "example" : "stock"}-${_opsDate(DateTime.now())}.csv',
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
    final icon = Container(
      width: compact ? 32 : 40,
      height: compact ? 32 : 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        color: f.color.withValues(alpha: .095),
      ),
      child: Icon(f.icon, color: f.color, size: compact ? 18 : 22),
    );
    final value = Text(
      '$count',
      style: TextStyle(
        color: _navy,
        fontSize: compact ? 22 : 25,
        height: 1.12,
        fontWeight: FontWeight.w700,
        letterSpacing: -.6,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
      ),
    );
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? const Color(0xfff3fdfa) : Colors.white,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: active ? _accent : _rule,
            width: active ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(13),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              changeResults(() => filter = active ? _StockFilter.all : f),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 11 : 16,
              vertical: compact ? 11 : 18,
            ),
            child: Row(
              children: [
                icon,
                SizedBox(width: compact ? 9 : 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      value,
                      const SizedBox(height: 5),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: compact ? 11.5 : 13,
                          color: active ? _accent : _subtle,
                          fontWeight: FontWeight.w500,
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

  void details(_StockLine line) {
    final info = {
      'Хувилбар': line.variant,
      'SKU': line.product.reference,
      'Баркод': line.product.barcode,
      'Салбар': widget.location,
      'Байршил': line.address,
      'Лот': line.lot,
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
              _DataLabel(demo: widget.demo),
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
            ? 'Нэр, SKU, баркод, лот'
            : 'Нэр, SKU, баркод, лот, байршлаар хайх',
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xff718094)),
        fillColor: const Color(0xfff9fafc),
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
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: _navy,
      side: const BorderSide(color: _rule),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    );
    final scanStyle = FilledButton.styleFrom(
      backgroundColor: _accent,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    );
    return ColoredBox(
      color: Colors.white,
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
                        foregroundColor: Colors.white,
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
            if (active || compact)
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
                  if (active)
                    TextButton(
                      onPressed: resetFilters,
                      child: const Text('Цэвэрлэх'),
                    ),
                  if (compact) ...[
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
      color: Color(0xfff7f9fb),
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
          color: f.color.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 7, color: f.color),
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

  Widget lineItem(_StockLine l, bool wide) {
    final low = l.matches(_StockFilter.low, minimum);
    final quantity = Text(
      _stockText(l.qty),
      textAlign: TextAlign.end,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        color: low ? _StockFilter.low.color : _navy,
        fontSize: 16,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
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
        if (l.product.imageUrl != null || widget.demo) ...[
          _ItemThumbnail(product: l.product, example: widget.demo),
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
        child: Icon(Icons.chevron_right, size: 18, color: Color(0xff91a0af)),
      ),
    );
    return InkWell(
      hoverColor: const Color(0xfff2fbf8),
      onTap: () => details(l),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: wide ? 18 : 13,
          vertical: wide ? 12 : 14,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xffe9edf2))),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            color: Color(0xff35445a),
            fontSize: 13.5,
            fontFeatures: [ui.FontFeature.tabularFigures()],
          ),
          child: wide
              ? Row(
                  children: [
                    Expanded(flex: 5, child: description),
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
                      child: Text(l.expiry.isEmpty ? '—' : l.expiry),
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
                        quantity,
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
                              l.expiry,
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
      final padding = compact ? 12.0 : 26.0;
      final gap = compact ? 8.0 : 14.0;
      final columns = compact ? 2 : 4;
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
            if (box.maxHeight > 450) ...[
              metrics,
              SizedBox(height: compact ? 12 : 20),
            ],
            Expanded(
              child: Material(
                color: Colors.white,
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

// Axonometric cartons share a single projection so the tape and labels line up.
class _WarehouseIllustration extends CustomPainter {
  const _WarehouseIllustration();
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 520, size.height / 410);
    canvas.translate(size.width / 2, size.height / 2 + scale * 55);
    canvas.scale(scale);
    Offset project(double x, double y, double z) =>
        Offset((x - y) * .90, (x + y) * .44 - z);
    final pen = Paint();
    void face(Color color, List<Offset> points) {
      canvas.drawPath(Path()..addPolygon(points, true), pen..color = color);
    }

    for (int i = -6; i <= 6; i++) {
      final v = i * 44.0;
      pen.color = const Color(0x20b8f6da);
      canvas.drawLine(project(-220, v, 0), project(220, v, 0), pen);
      canvas.drawLine(project(v, -220, 0), project(v, 220, 0), pen);
    }
    void carton(
      double x,
      double y,
      double z,
      double w,
      double h,
      Color top,
      Color left,
      Color right,
    ) {
      Offset point(double a, double b, double c) =>
          project(x + w * a, y + w * b, z + h * c);
      face(left, [
        point(0, 1, 0),
        point(1, 1, 0),
        point(1, 1, 1),
        point(0, 1, 1),
      ]);
      face(right, [
        point(1, 0, 0),
        point(1, 1, 0),
        point(1, 1, 1),
        point(1, 0, 1),
      ]);
      face(top, [
        point(0, 0, 1),
        point(1, 0, 1),
        point(1, 1, 1),
        point(0, 1, 1),
      ]);
      face(const Color(0x91ffffff), [
        point(.41, 0, 1),
        point(.59, 0, 1),
        point(.59, 1, 1),
        point(.41, 1, 1),
      ]);
      face(const Color(0x88ffffff), [
        point(.41, 1, 1),
        point(.59, 1, 1),
        point(.59, 1, .78),
        point(.41, 1, .78),
      ]);
      face(Colors.white, [
        point(.1, 1, .15),
        point(.54, 1, .15),
        point(.54, 1, .48),
        point(.1, 1, .48),
      ]);
      for (int i = 0; i < 11; i++) {
        final a = .145 + i * .032;
        pen.color = _railColor;
        canvas.drawLine(
          point(a, 1, .22),
          point(a, 1, .41),
          pen..strokeWidth = i % 3 == 0 ? 2 : 1,
        );
      }
      pen.strokeWidth = 1;
    }

    for (final base in [(-116.0, -116.0), (-116.0, 6.0), (6.0, -116.0)]) {
      carton(
        base.$1,
        base.$2,
        0,
        110,
        93,
        const Color(0xffd9fff0),
        const Color(0xff91d8ba),
        const Color(0xff49ad94),
      );
    }
    carton(
      -116,
      -116,
      93,
      110,
      93,
      const Color(0xfff1fff8),
      const Color(0xffcdeadd),
      const Color(0xff85c4b2),
    );
    carton(
      18,
      18,
      0,
      102,
      89,
      const Color(0xffffdd99),
      const Color(0xffefb866),
      const Color(0xffcb824b),
    );
  }

  @override
  bool shouldRepaint(_WarehouseIllustration oldDelegate) => false;
}

class _ItemThumbnail extends StatelessWidget {
  const _ItemThumbnail({required this.product, required this.example});
  final Product product;
  final bool example;
  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xfff4f6f8),
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: const Color(0xffe8edf2)),
    ),
    child: example
        ? CustomPaint(painter: _SamplePackaging(product.reference))
        : Image.network(
            product.imageUrl!,
            fit: BoxFit.contain,
            errorBuilder: (_, error, stack) =>
                const Icon(Icons.inventory_2_outlined, color: _subtle),
          ),
  );
}

// Small sample illustrations are only shown for the demo catalog.
class _SamplePackaging extends CustomPainter {
  const _SamplePackaging(this.sku);
  final String sku;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 40);
    final brush = Paint();
    const dark = Color(0xff344359),
        white = Color(0xffffffff),
        silver = Color(0xffc3ced9);
    final accent = switch (sku) {
      'BOND-05' => const Color(0xff1d91bc),
      'FLOW-A1' => const Color(0xffa790d2),
      'FLOW-A2' => const Color(0xff00a2a0),
      'CEM-02' => const Color(0xffdd8156),
      'TEMP-01' => const Color(0xff298878),
      'SIL-01' => const Color(0xff4072c4),
      _ => const Color(0xff6580b0),
    };
    void block(
      double left,
      double top,
      double w,
      double h,
      Color color, {
      double radius = 1,
    }) {
      final rect = Rect.fromLTWH(left, top, w, h);
      brush.color = Colors.white;
      brush.shader = ui.Gradient.linear(
        rect.topLeft,
        rect.topRight,
        [
          Color.lerp(color, Colors.black, .17)!,
          Color.lerp(color, Colors.white, .22)!,
          color,
          Color.lerp(color, Colors.black, .2)!,
        ],
        const [0, .32, .65, 1],
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        brush,
      );
      brush.shader = null;
    }

    canvas.drawOval(
      const Rect.fromLTWH(8, 32, 25, 4),
      brush..color = const Color(0x190f263a),
    );
    if (sku.startsWith('FLOW')) {
      canvas.translate(20, 20);
      canvas.rotate(.72);
      block(-2, -21, 4, 14, dark);
      block(-6, -21, 12, 2, dark);
      block(-8, -12, 16, 2, dark);
      block(-5, -10, 10, 23, dark, radius: 2);
      block(-5, -7, 10, 15, white);
      block(-5, -4, 10, 6, accent);
      block(-2, 12, 4, 5, dark);
      block(-1, 16, 2, 6, silver);
    } else if (sku == 'DISC-12') {
      for (final offset in [0.0, 7.0]) {
        final center = Offset(16 + offset, 23 - offset);
        canvas.drawCircle(center, 11, brush..color = dark);
        canvas.drawCircle(
          center.translate(0, -1),
          10,
          brush..color = offset == 0 ? accent : const Color(0xffdbac68),
        );
        canvas.drawCircle(center.translate(0, -1), 3, brush..color = white);
        canvas.drawCircle(center.translate(0, -1), 1.6, brush..color = dark);
      }
    } else if (sku == 'TEMP-01' || sku == 'SIL-01') {
      block(7, 14, 26, 20, white, radius: 4);
      block(6, 9, 28, 8, accent, radius: 3);
      block(7, 20, 26, 7, accent);
      block(15, 22, 10, 2, white);
    } else {
      block(15, 4, 10, 10, dark, radius: 2);
      block(11, 13, 18, 22, accent, radius: 4);
      block(11, 17, 18, 13, white);
      block(11, 22, 18, 5, accent);
      block(15, 18, 10, 2, dark);
    }
  }

  @override
  bool shouldRepaint(_SamplePackaging old) => old.sku != sku;
}
