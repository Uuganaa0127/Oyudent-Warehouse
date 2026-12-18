part of '../main.dart';

class WarehouseHome extends StatefulWidget {
  const WarehouseHome({super.key, required this.token, required this.userName});
  final String token, userName;
  @override
  State<WarehouseHome> createState() => _WarehouseHomeState();
}

class _WarehouseHomeState extends State<WarehouseHome> {
  static const labels = ['Бараа', 'Орлого', 'Туслах утга', 'Хяналт', 'Тойм'];
  static const icons = [
    Icons.inventory_2_outlined,
    Icons.move_to_inbox_outlined,
    Icons.tune,
    Icons.fact_check_outlined,
    Icons.dashboard_outlined,
  ];
  late final api = OyudentApi(widget.token);
  List<Map<String, dynamic>> branches = [], catalog = [];
  List<_ProductGroup> groups = [];
  final examples = <String, _WarehouseExample>{};
  List<Map<String, dynamic>> stockRows = [];
  String? branch, issue;
  int tab = 4, revision = 0;
  bool busy = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({String? selected}) async {
    final version = ++revision;
    setState(() {
      busy = true;
      issue = null;
      branch = selected ?? branch;
      groups = [];
    });
    try {
      final data = await Future.wait([
        api.get('/branch/ref'),
        api.get('/product/list?no_paginate=1&sort=-created_at,-id'),
      ]);
      if (!mounted || version != revision) return;
      final locations = _asMapList(data.first)
          .where((b) => b['id'] != null)
          .toList();
      final products = _asMapList(data.last);
      final id = locations.any((b) => b['id'].toString() == branch)
          ? branch
          : locations.isEmpty
          ? null
          : locations.first['id'].toString();
      final stock = id == null
          ? <Map<String, dynamic>>[]
          : await _incomingStocks(api, id);
      if (!mounted || version != revision) return;
      setState(() {
        branches = locations;
        branch = id;
        catalog = products;
        stockRows = stock;
        groups = _ProductGroup.byProduct(_mergeWarehouseStock(products, stock));
        busy = false;
      });
    } catch (e) {
      if (mounted && version == revision)
        setState(() {
          issue = e.toString();
          busy = false;
        });
    }
  }

  String branchName(Map<String, dynamic> b) =>
      (b['name'] ?? b['branch_name'] ?? b['id']).toString();

  _OperationsHub get hub => _OperationsHub(
    key: ValueKey(branch),
    api: api,
    refresh: () => load(),
    stock: stockRows,
    branches: branches,
    branchId: branch!,
    example: examples.putIfAbsent(branch!, _WarehouseExample.new),
    userName: widget.userName,
  );

  Widget page() {
    if (tab == 2) return _ReferencePage(apiToken: widget.token);
    if (busy) return const Center(child: CircularProgressIndicator());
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
        rows: [for (final group in groups) ...group.lines],
        location: branchName(
          branches.firstWhere((b) => b['id'].toString() == branch),
        ),
        demo: false,
        traceLot: (code) => hub.open(context, _WarehouseTool.trace, lot: code),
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
          if (id != branch) return false;
          setState(() {
            stockRows = stock;
            groups = _ProductGroup.byProduct(
              _mergeWarehouseStock(catalog, stock),
            );
          });
          return true;
        },
      );
    return ProductsPage(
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
    const order = [4, 0, 1, 3, 2];
    final wide = MediaQuery.sizeOf(context).width >= 980;
    return _WarehouseLayout(
      user: widget.userName,
      selected: order.indexOf(tab),
      entries: [for (final i in order) (title: labels[i], icon: icons[i])],
      onSelect: (index) => setState(() => tab = order[index]),
      onExit: () => Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginPage())),
      actions: [
        if (branches.isNotEmpty)
          SizedBox(
            width: wide ? 210 : 130,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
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
                onChanged: busy
                    ? null
                    : (v) {
                        if (v != null && v != branch) load(selected: v);
                      },
              ),
            ),
          ),
        if (tab == 4 || tab == 0 || tab == 3)
          IconButton(
            tooltip: 'Шинэчлэх',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: busy ? null : load,
          ),
      ],
      body: page(),
    );
  }
}
