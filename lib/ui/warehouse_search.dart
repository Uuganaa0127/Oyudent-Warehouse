part of '../main.dart';

class _WarehouseSearch extends StatefulWidget {
  final String token, query, maker;
  final List<Map<String, dynamic>>? cachedStocks, knownProducts;
  final ValueChanged<List<Map<String, dynamic>>>? onLoaded;
  final bool selectable;
  final String? branch;
  final List<_Row> branches;
  const _WarehouseSearch(
    this.token, {
    required this.branch,
    required this.branches,
    this.query = '',
    this.maker = '',
    this.selectable = false,
    this.cachedStocks,
    this.knownProducts,
    this.onLoaded,
  });
  @override
  State<_WarehouseSearch> createState() => _WarehouseSearchState();
}

class _WarehouseSearchState extends State<_WarehouseSearch> {
  late String query = widget.query, maker = widget.maker;
  bool loading = true;
  String? error;
  List<Product> stocks = [];
  String norm(dynamic v) => (v ?? '')
      .toString()
      .toLowerCase()
      .replaceAll('besmile', 'bsm')
      .replaceAll('циркон', 'zirconia')
      .replaceAll('0m', 'om');
  @override
  void initState() {
    super.initState();
    if (widget.cachedStocks != null) {
      stocks = widget.cachedStocks!
          .where(
            (r) =>
                _matchesBranch(r, widget.branch ?? '', refs: widget.branches),
          )
          .map(Product.fromApi)
          .toList();
      loading = false;
    } else {
      load();
    }
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final api = OyudentApi(widget.token);
      final branch = widget.branch;
      if (branch == null || branch.isEmpty)
        throw const FormatException('Салбар сонгоно уу.');
      final products =
          widget.knownProducts ??
          _asMapList(
            await api.get(
              '/product/list?no_paginate=1&branch_id=${Uri.encodeQueryComponent(branch)}',
            ),
          );
      final catalog = {
        for (final p in products)
          if (_matchesBranch(
            p,
            branch,
            refs: widget.branches,
            allowUnscoped: true,
          ))
            p['id'].toString(): _catalogMetadata(p, branch, widget.branches)
              ..remove('id'),
      };
      final stock = await _incomingStocks(
        api,
        branch,
        refs: widget.branches,
        includeNumbers: true,
      );
      if (mounted) {
        final rows = [
          for (final r in stock)
            if ((_amount(r['quantity']) ?? 0) > 0)
              <String, dynamic>{...?catalog[r['product_id']?.toString()], ...r},
        ];
        setState(() => stocks = rows.map(Product.fromApi).toList());
        widget.onLoaded?.call(rows);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = norm(query)
        .split(RegExp(r'[^a-zа-яёөү0-9]+'))
        .where((x) => x.isNotEmpty)
        .toSet();
    final matches = <({int score, Product product})>[];
    for (final product in stocks) {
      final row = product.apiStock!;
      final brand = norm(row['supplier_name']).trim();
      final preferred =
          brand.isNotEmpty &&
          maker.trim().isNotEmpty &&
          (norm(maker).contains(brand) || brand.contains(norm(maker).trim()));
      if (maker.trim().isNotEmpty && !preferred) continue;
      final text = norm(
        [
          product.name,
          row['variant_name'],
          row['product_name'],
          row['product_mn_name'],
          row['size_name'],
          row['color_name'],
          row['sku'],
          row['product_code'],
          row['reference'],
          row['lot_number'],
          row['batch_number'],
          row['lot_no'],
          row['barcode'],
          _invoiceNumber(row),
          row['warehouse_name'],
          row['shelf_label'],
          brand,
        ].join(' '),
      );
      final count = words.where(text.contains).length;
      if (words.isNotEmpty && count == 0 && !preferred) continue;
      matches.add((
        score:
            (preferred ? 10000 : 0) +
            count * 10 +
            (query.trim().isNotEmpty && text.contains(norm(query).trim())
                ? 5
                : 0),
        product: product,
      ));
    }
    if (words.isNotEmpty) matches.sort((a, b) => b.score.compareTo(a.score));
    final groups = _ProductGroup.byProduct(matches.map((m) => m.product));
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 650),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Агуулахын үлдэгдэл хайх',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              TextFormField(
                initialValue: maker,
                decoration: const InputDecoration(labelText: 'Үйлдвэрлэгч'),
                onChanged: (s) => setState(() => maker = s),
              ),
              TextFormField(
                initialValue: query,
                decoration: const InputDecoration(
                  labelText: 'Нэр, код, нэхэмжлэх №, хэмжээ эсвэл өнгө',
                ),
                onChanged: (s) => setState(() => query = s),
              ),
              if (widget.selectable)
                TextButton.icon(
                  icon: const Icon(Icons.search),
                  label: const Text(
                    'Тохирох үлдэгдэл алга уу? Каталогоос хувилбар сонгох',
                  ),
                  onPressed: () =>
                      Navigator.pop(context, {'browse_catalog': true}),
                ),
              Expanded(
                child: loading
                    ? const _BusyBar('Агуулахын үлдэгдлийг ачаалж байна…')
                    : error != null
                    ? Center(
                        child: TextButton(
                          onPressed: load,
                          child: Text('$error · Дахин оролдох'),
                        ),
                      )
                    : matches.isEmpty
                    ? const Center(
                        child: Text(
                          'Хайлтанд тохирох үлдэгдэлтэй бараа олдсонгүй.',
                        ),
                      )
                    : ListView.builder(
                        itemCount: groups.length,
                        itemBuilder: (_, i) {
                          final group = groups[i];
                          final p = group.product;
                          return ListTile(
                            title: Text(p.name),
                            subtitle: Text(
                              group.multiple
                                  ? group.optionsLabel
                                  : [
                                      p.apiStock?['scope'],
                                      _optionDescription(p),
                                    ].whereType<String>().join(' · '),
                            ),
                            trailing: Text(
                              'Үлдэгдэл: ${_stockText(group.branchQuantity)}',
                            ),
                            onTap: group.multiple || widget.selectable
                                ? () async {
                                    final choice = group.multiple
                                        ? await showDialog<Product>(
                                            context: context,
                                            builder: (_) => _StockOptions(
                                              group: group,
                                              query: '',
                                              stockFor: (p) => p.oyudentStock,
                                              selectable: widget.selectable,
                                            ),
                                          )
                                        : p;
                                    if (mounted &&
                                        widget.selectable &&
                                        choice != null)
                                      Navigator.pop(context, choice.apiStock);
                                  }
                                : null,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
