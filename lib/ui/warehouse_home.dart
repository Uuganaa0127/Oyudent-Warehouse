part of '../main.dart';

class WarehouseHome extends StatefulWidget {
  const WarehouseHome({
    super.key,
    required this.token,
    required this.userName,
    this.userId,
    this.countAccess = CountAccess.none,
  });
  final CountAccess countAccess;
  final String? userId;
  final String token, userName;
  @override
  State<WarehouseHome> createState() => _WarehouseHomeState();
}

class _WarehouseHomeState extends State<WarehouseHome> {
  static const labels = [
    'Бараа',
    'Орлого',
    'Туслах утга',
    'Хяналт',
    'Тойм',
    'Тооллого',
    'Агуулах',
    'Тооллого хянах',
  ];
  static const icons = [
    Icons.inventory_2_outlined,
    Icons.move_to_inbox_outlined,
    Icons.tune,
    Icons.fact_check_outlined,
    Icons.dashboard_outlined,
    Icons.playlist_add_check_rounded,
    Icons.warehouse_outlined,
    Icons.fact_check_rounded,
  ];
  late final api = OyudentApi(widget.token);
  List<Map<String, dynamic>> branches = [], catalog = [];
  List<_ProductGroup> groups = [];
  final books = <String, _CountBook>{};

  List<Map<String, dynamic>> stockRows = [];
  String? branch, issue;
  int tab = 4, revision = 0;
  bool busy = true;
  bool refreshAfterShelves = false;
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updates.checkOnce();
      });
    }
    load();
  }

  Future<void> load({String? selected}) async {
    final version = ++revision;
    setState(() {
      busy = true;
      issue = null;
      branch = selected ?? branch;
      refreshAfterShelves = false;
      groups = [];
      stockRows = [];
      catalog = [];
    });
    try {
      final locations = _branchRefs(await api.get('/branch/ref'));
      if (!mounted || version != revision) return;
      branches = locations;
      if (branch != null &&
          !locations.any((b) => b['id'].toString() == branch)) {
        branch = null;
        throw const FormatException(
          'Салбарын эрх өөрчлөгдсөн байна. Салбар сонгоно уу.',
        );
      }
      final id = branch ?? locations.firstOrNull?['id']?.toString();
      setState(() {
        branch = id;
        if (id == null) busy = false;
      });
      if (id == null) return;
      final (catalogResult, stock) = await (
        _branchCatalog(api, id, locations),
        _incomingStocks(api, id, refs: locations, includeNumbers: true),
      ).wait;
      if (!mounted || version != revision || branch != id) return;
      setState(() {
        catalog = catalogResult.products;
        _applyStock(stock);
        busy = false;
      });
      if (catalogResult.warning case final warning?) _notice(context, warning);
    } catch (e) {
      final failure = e is ParallelWaitError
          ? e.errors.toString()
          : e.toString();
      if (mounted && version == revision)
        setState(() {
          issue = failure;
          busy = false;
        });
    }
  }

  void _applyStock(List<_Row> stock) {
    stockRows = stock;
    groups = _ProductGroup.byProduct(_mergeWarehouseStock(catalog, stock));
  }

  String branchName(Map<String, dynamic> b) =>
      (b['name'] ?? b['branch_name'] ?? b['id']).toString();

  _OperationsHub get hub => _OperationsHub(
    key: ValueKey(branch),
    api: api,
    refresh: () {
      if (mounted) load();
    },
    book: books.putIfAbsent(
      branch!,
      () => _CountBook(
        'oyudent.count.v1.${jsonEncode([widget.userId ?? widget.userName, branch])}',
      ),
    ),
    products: [for (final g in groups) ...g.lines],
    stock: stockRows,
    catalog: catalog,
    branches: branches,
    branchId: branch!,
    userName: widget.userName,
  );

  Widget page() {
    if (busy) return const Center(child: CircularProgressIndicator());
    if (tab == 2 && branch != null)
      return _ReferencePage(
        key: ValueKey(branch),
        apiToken: widget.token,
        branch: branch!,
        branches: branches,
      );
    final pageVersion = revision;
    if (tab == 6 && branch != null)
      return ShelfPage(
        key: ValueKey(branch),
        api: api,
        branch: branch!,
        branches: branches,
        embedded: true,
        stock: stockRows,
        onChanged: () {
          if (mounted && pageVersion == revision) refreshAfterShelves = true;
        },
        onInvoice: () async {
          final saved = await Navigator.push<_IncomingReceipt>(
            context,
            MaterialPageRoute(
              builder: (_) => _PiReview(
                token: widget.token,
                branch: branch,
                branches: branches,
                reload: load,
              ),
            ),
          );
          if (saved != null && mounted) await load();
        },
      );
    if (issue != null)
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(issue!, textAlign: TextAlign.center),
            TextButton(onPressed: load, child: const Text('Дахин оролдох')),
          ],
        ),
      );
    if (branch == null)
      return const Center(
        child: Text('Таны бүртгэлд салбар оноогоогүй байна.'),
      );
    if (tab == 4)
      return _StockDashboard(
        key: ValueKey(branch),
        rows: [
          for (final group in groups)
            for (final line in group.lines)
              if (line.apiStock?['catalog_only'] != true) line,
        ],
        location: branchName(
          branches.firstWhere((b) => b['id'].toString() == branch),
        ),
        openInvoice: (row) {
          final id = _orderInvoiceId(row).toString();
          final selected = branch!;
          Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => _InvoiceProducts(
                incoming: true,
                title: _invoiceTitle(row),
                info: 'Орлогын баримт',
                load: () => _invoiceLines(api, selected, id, refs: branches),
              ),
            ),
          );
        },
        summary: _CostBanner(
          key: ValueKey((branch, stockRows)),
          api: api,
          branch: branch!,
          refs: branches,
          rows: stockRows,
          onInvoices: () => setState(() => tab = 1),
        ),
        onCount: (query, missing) => hub.startCount(context, query, missing),
        traceLot: (code) => hub.trace(context, code),
      );
    if (tab == 3) return hub;
    if (tab == 1)
      return IncomingInvoicesPage(
        key: ValueKey(branch),
        branches: branches,
        apiToken: widget.token,
        initialBranchId: branch,
        onReload: load,
        onStock: (id, stock) {
          if (!mounted || busy || pageVersion != revision || id != branch)
            return false;
          setState(() => _applyStock(stock));
          return true;
        },
      );
    return ProductsPage(
      key: ValueKey(branch),
      branch: branch!,
      branches: branches,
      groups: groups,
      warehouse: branchName(
        branches.firstWhere((b) => b['id'].toString() == branch),
      ),
      stockFor: (p) => p.oyudentStock,
      apiToken: widget.token,
      onReload: load,
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = [
      4,
      6,
      0,
      1,
      5,
      if (widget.countAccess != CountAccess.none) 7,
      3,
      2,
    ];
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 980;
    return _WarehouseLayout(
      user: widget.userName,
      selected: order.indexOf(tab),
      entries: [for (final i in order) (title: labels[i], icon: icons[i])],
      onSelect: (index) {
        if (order[index] == 7) {
          if (branch == null ||
              busy ||
              !branches.any((b) => b['id'].toString() == branch)) {
            _notice(context, 'Салбар сонгоно уу.');
            return;
          }
          final selected = branch!;
          final name = branchName(
            branches.firstWhere((b) => b['id'].toString() == selected),
          );
          Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => _CountReview(
                api: api,
                branch: selected,
                branchName: name,
                refs: branches,
                canDecide: widget.countAccess == CountAccess.decide,
                onChanged: () {
                  if (mounted) load();
                },
              ),
            ),
          );
          return;
        }
        if (order[index] == 5) {
          if (!busy && issue == null && branch != null) {
            hub.startCount(context, '', false);
          } else {
            _notice(
              context,
              busy
                  ? 'Үлдэгдэл ачаалж байна.'
                  : 'Салбарын үлдэгдлийг шинэчилнэ үү.',
            );
          }
          return;
        }
        if (tab == order[index]) return;
        final reload = tab == 6 && refreshAfterShelves;
        setState(() => tab = order[index]);
        if (reload) load();
      },
      onExit: () => Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginPage())),
      onCompare: tab == 4 && !busy && issue == null && branches.isNotEmpty
          ? () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => _BranchOverview(
                  api: api,
                  branches: branches,
                  catalog: catalog,
                ),
              ),
            )
          : null,
      actions: [
        if (OyudentApi.inboxEnabled && !busy && branch != null)
          _InboxBell(
            key: ValueKey(('requests', branch)),
            branch: branch!,
            api: api,
            branches: branches,
            products: groups.expand((g) => g.lines),
            reload: load,
          ),
        if (tab == 4 || tab == 0 || tab == 3)
          IconButton(
            tooltip: 'Шинэчлэх',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: busy ? null : load,
          ),
        if (branches.isNotEmpty)
          Container(
            width: wide
                ? 196
                : (width >= 520
                      ? 165
                      : width < 350
                      ? 98
                      : 114),
            height: wide ? 48 : 42,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 7),
            decoration: BoxDecoration(
              color: activeSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: green.withValues(alpha: .4)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                dropdownColor: deepSpaceMid,
                hint: const Text('Салбар'),
                borderRadius: BorderRadius.circular(12),
                icon: const Icon(
                  Icons.expand_more_rounded,
                  color: green,
                  size: 20,
                ),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: wide ? 15 : 13,
                  fontWeight: FontWeight.w600,
                  color: green,
                ),
                selectedItemBuilder: (context) => [
                  for (final b in branches)
                    Row(
                      children: [
                        if (width >= 520) ...[
                          const Icon(
                            Icons.storefront_outlined,
                            size: 19,
                            color: green,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (wide)
                                const Text(
                                  'САЛБАР',
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                              Text(
                                branchName(b),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
                value: branches.any((b) => b['id'].toString() == branch)
                    ? branch
                    : null,
                items: [
                  for (final b in branches)
                    DropdownMenuItem(
                      value: b['id'].toString(),
                      child: Text(
                        branchName(b),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null && v != branch) {
                    ScaffoldMessenger.of(context).clearSnackBars();
                    load(selected: v);
                  }
                },
              ),
            ),
          ),
      ],
      body: page(),
    );
  }
}
