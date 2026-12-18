part of '../main.dart';

class IncomingInvoicesPage extends StatefulWidget {
  final List<Map<String, dynamic>> branches;
  final String apiToken;
  final String? initialBranchId;
  final Future<void> Function() onReload;
  final bool Function(String, List<Map<String, dynamic>>) onStock;
  const IncomingInvoicesPage({
    super.key,
    this.branches = const [],
    required this.apiToken,
    required this.initialBranchId,
    required this.onReload,
    required this.onStock,
  });
  @override
  State<IncomingInvoicesPage> createState() => _IncomingInvoicesPageState();
}

class _IncomingInvoicesPageState extends State<IncomingInvoicesPage> {
  late final OyudentApi api = OyudentApi(widget.apiToken);
  List<Map<String, dynamic>> invoices = [];
  bool loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  bool outgoing = false;
  int listRevision = 0;
  String query = '';
  Future<void> _load() async {
    final version = ++listRevision;
    final branch = widget.initialBranchId;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final route = outgoing ? '/order/list' : '/in-invoice/list';
      final body = await api.get(
        '$route?no_paginate=1&sort=-created_at,-id${branch == null ? '' : '&branch_id=${Uri.encodeQueryComponent(branch)}'}',
      );
      if (mounted && listRevision == version)
        setState(
          () =>
              invoices = _asMapList(body)
                  .where((r) => branch == null || _atBranch(r, branch))
                  .toList(),
        );
    } catch (e) {
      if (mounted && listRevision == version) setState(() => error = '$e');
    } finally {
      if (mounted && listRevision == version) setState(() => loading = false);
    }
  }

  void openInvoice(_Row invoice) {
    final id =
        (invoice['id'] ??
                (outgoing ? invoice['order_id'] : invoice['in_invoice_id']) ??
                '')
            .toString();
    final branch = (widget.initialBranchId ?? invoice['branch_id'] ?? '')
        .toString();
    final sale = outgoing;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _InvoiceProducts(
          title: _invoiceTitle(invoice),
          info: _joinFields([
            sale ? 'Зарлага' : 'Орлого',
            invoice['branch_name'],
            _invoiceDate(invoice),
            invoice['company_name'],
          ]),
          incoming: !sale,
          load: () => _invoiceLines(api, branch, id, outgoing: sale),
        ),
      ),
    );
  }

  _IncomingReceipt? lastReceipt;
  String? feedback;
  bool checking = false, warning = false;
  int checkRevision = 0;

  Future<void> _check(_IncomingReceipt receipt) async {
    final revision = ++checkRevision;
    lastReceipt = receipt;
    final title = receipt.historical
        ? 'Баримтын үлдэгдэл'
        : 'Орлогын баримт хадгалагдлаа';
    final prefix =
        '$title · ${receipt.location}${receipt.reference.isEmpty ? '' : ' · ${receipt.reference}'}';
    setState(() {
      checking = true;
      warning = false;
      feedback = '$prefix. Үлдэгдэл шалгаж байна…';
    });
    try {
      final stocks = await _incomingStocks(api, receipt.branch);
      if (!mounted || revision != checkRevision) return;
      final report = receipt.check(stocks);
      final shown = widget.onStock(receipt.branch, stocks);
      setState(() {
        warning = !report.confirmed;
        feedback =
            '$prefix. ${report.text}'
            '${report.confirmed
                ? ''
                : receipt.historical
                ? ' Борлуулалт болон зарлагын хөдөлгөөнийг шалгана уу.'
                : ' Үлдэгдэл бүрэн баталгаажаагүй байна.'}'
            '${shown ? '' : ' Энэ үлдэгдлийг харахын тулд борлуулалтын салбараа сонгоно уу.'}';
      });
    } catch (e) {
      if (mounted && revision == checkRevision)
        setState(() {
          warning = true;
          feedback = '$prefix. Үлдэгдэл шалгаж чадсангүй: $e';
        });
    } finally {
      if (mounted && revision == checkRevision)
        setState(() => checking = false);
    }
  }

  Future<void> _afterSave(_IncomingReceipt receipt) async {
    if (!mounted) return;
    await Future.wait([_check(receipt), _load()]);
  }

  Future<void> _inspect(Map<String, dynamic> invoice) async {
    final revision = ++checkRevision;
    setState(() {
      checking = true;
      warning = false;
      lastReceipt = null;
      feedback = 'Баримтын үлдэгдэл шалгаж байна…';
    });
    try {
      final id = invoice['id'].toString();
      final details = await _invoiceLines(
        api,
        (widget.initialBranchId ?? invoice['branch_id']).toString(),
        id,
      );
      if (!mounted || revision != checkRevision) return;
      if (details.isEmpty) throw Exception('Баримтын барааны мөр олдсонгүй.');
      await _check(
        _IncomingReceipt(
          id: id,
          branch: (invoice['branch_id'] ?? details.first['branch_id'])
              .toString(),
          location: [
            invoice['branch_name'],
            ...details.map((r) => r['warehouse_name']).toSet(),
          ].whereType<String>().join(' · '),
          reference: (invoice['invoice_number'] ?? '').toString(),
          historical: true,
          expected: _availableByLocation(
            details.map(
              (r) => {...r, 'quantity': r['first_quantity'] ?? r['quantity']},
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted && revision == checkRevision)
        setState(() {
          checking = false;
          warning = true;
          feedback = 'Үлдэгдэл шалгаж чадсангүй: $e';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final terms = _searchTerms(query);
    final visible = invoices
        .where(
          (r) => terms.every(
            _joinFields([
              _invoiceTitle(r),
              _invoiceDate(r),
              r['company_name'],
              r['branch_name'],
            ]).toLowerCase().contains,
          ),
        )
        .toList();
    final addReceipt = FilledButton.icon(
      onPressed: widget.apiToken.isEmpty
          ? null
          : () async {
              final saved = await showDialog<_IncomingReceipt>(
                barrierDismissible: false,
                context: context,
                builder: (_) => _IncomingInvoiceDialog(
                  apiToken: widget.apiToken,
                  initialBranchId: widget.initialBranchId,
                  onProductSaved: widget.onReload,
                ),
              );
              if (saved != null && mounted) await _afterSave(saved);
            },
      icon: const Icon(Icons.add),
      label: const Text('Орлого нэмэх'),
    );
    return Column(
      children: [
        if (!outgoing)
          _TopBar(
            title: 'Орлогын баримт',
            subtitle: 'Агуулахад бараа хүлээн авч, орлогын баримт бүртгэнэ.',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                addReceipt,
                IconButton(
                  tooltip: 'Хоёр агуулахаас хайх',
                  icon: const Icon(Icons.warehouse_outlined),
                  onPressed: widget.apiToken.isEmpty
                      ? null
                      : () => showDialog(
                          context: context,
                          builder: (_) => _WarehouseSearch(widget.apiToken),
                        ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: const Text('AI нэхэмжлэх таних'),
                  onPressed: widget.apiToken.isEmpty
                      ? null
                      : () async {
                          final saved = await Navigator.push<_IncomingReceipt>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => _PiReview(
                                token: widget.apiToken,
                                branch: widget.initialBranchId,
                                reload: widget.onReload,
                              ),
                            ),
                          );
                          if (saved != null && mounted) await _afterSave(saved);
                        },
                ),
                IconButton(
                  onPressed: loading ? null : _load,
                  tooltip: 'Шинэчлэх',
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              DropdownButton<bool>(
                value: outgoing,
                items: const [
                  DropdownMenuItem(value: false, child: Text('Орлогын баримт')),
                  DropdownMenuItem(value: true, child: Text('Зарлагын баримт')),
                ],
                onChanged: (v) {
                  if (v != null && v != outgoing) {
                    setState(() {
                      outgoing = v;
                      feedback = null;
                      query = '';
                      checkRevision++;
                      checking = false;
                    });
                    _load();
                  }
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: ValueKey(outgoing),
                  onChanged: (s) => setState(() => query = s),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Дугаар, огноо',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (feedback != null)
          Material(
            color: warning ? warningSurface : activeSurface,
            child: ListTile(
              leading: Icon(
                warning ? Icons.info_outline : Icons.inventory_2_outlined,
              ),
              title: Text(feedback!),
              trailing: checking
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : lastReceipt == null
                  ? null
                  : IconButton(
                      tooltip: 'Үлдэгдэл дахин шалгах',
                      icon: const Icon(Icons.refresh),
                      onPressed: () => _check(lastReceipt!),
                    ),
            ),
          ),
        Expanded(
          child: loading
              ? const _BusyBar('Нэхэмжлэх ачаалж байна…')
              : error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Нэхэмжлэх ачаалж чадсангүй: $error'),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Дахин оролдох'),
                      ),
                    ],
                  ),
                )
              : visible.isEmpty
              ? const Center(child: Text('Нэхэмжлэх олдсонгүй.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final invoice = visible[index];
                    final amount = _amount(
                      invoice['total_gross_amount'] ??
                          invoice['gross_amount_after'] ??
                          invoice['total'],
                    );
                    return Card(
                      shape: _panelShape,
                      clipBehavior: Clip.antiAlias,
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        onTap: () => openInvoice(invoice),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(15, 12, 10, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _invoiceTitle(invoice),
                                      style: const TextStyle(
                                        color: ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  if (amount != null)
                                    Text(
                                      _mnt(amount),
                                      style: const TextStyle(
                                        color: _accent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: _subtle,
                                  ),
                                ],
                              ),
                              Text(
                                _joinFields([
                                  _invoiceDate(invoice),
                                  invoice['branch_name'],
                                  invoice['company_name'],
                                  invoice['status_name'],
                                ]),
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      'Бараа харах',
                                      style: TextStyle(
                                        color: _accent,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (!outgoing) ...[
                                    IconButton(
                                      tooltip: 'Баримтын үлдэгдэл шалгах',
                                      onPressed:
                                          checking || invoice['id'] == null
                                          ? null
                                          : () => _inspect(invoice),
                                      icon: const Icon(
                                        Icons.inventory_outlined,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Орлогын баримт засах',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: invoice['id'] == null
                                          ? null
                                          : () async {
                                              final saved =
                                                  await showDialog<
                                                    _IncomingReceipt
                                                  >(
                                                    barrierDismissible: false,
                                                    context: context,
                                                    builder: (_) =>
                                                        _IncomingInvoiceDialog(
                                                          invoice: invoice,
                                                          apiToken:
                                                              widget.apiToken,
                                                          initialBranchId: widget
                                                              .initialBranchId,
                                                          onProductSaved:
                                                              widget.onReload,
                                                        ),
                                                  );
                                              if (saved != null && mounted)
                                                await _afterSave(saved);
                                            },
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _IncomingLine {
  String? shelfId;
  String? sourceName;
  String sourcePrice = '', pieces = '1';
  bool pricePerPiece = false;
  String? productId, variantId, warehouseId;
  String? stockId, originalProductId, originalVariantId, originalWarehouseId;
  bool? includeInStockReport;
  String? get matchingStockId =>
      productId == originalProductId &&
          variantId == originalVariantId &&
          warehouseId == originalWarehouseId
      ? stockId
      : null;
  List<Map<String, dynamic>> variants = [];
  int variantRequest = 0;
  bool loadingVariants = false, variantFailed = false;
  final productQuery = TextEditingController();
  final lotNumber = TextEditingController(),
      quantity = TextEditingController(text: '1'),
      unitCost = TextEditingController(text: '0'),
      netPrice = TextEditingController(text: '0'),
      grossPrice = TextEditingController(text: '0');
  DateTime? expirationDate;
  void dispose() {
    productQuery.dispose();
    lotNumber.dispose();
    quantity.dispose();
    unitCost.dispose();
    netPrice.dispose();
    grossPrice.dispose();
  }
}

class _IncomingInvoiceDialog extends StatefulWidget {
  final String apiToken;
  final String? initialBranchId;
  final Map<String, dynamic>? invoice, pi;
  final Future<void> Function() onProductSaved;
  const _IncomingInvoiceDialog({
    required this.apiToken,
    required this.initialBranchId,
    this.invoice,
    this.pi,
    required this.onProductSaved,
  });
  @override
  State<_IncomingInvoiceDialog> createState() => _IncomingInvoiceDialogState();
}

class _IncomingInvoiceDialogState extends State<_IncomingInvoiceDialog> {
  late final OyudentApi api = OyudentApi(widget.apiToken);
  final invoiceNumber = TextEditingController();
  DateTime invoiceDate = DateTime.now();
  final shipmentTerms = _ShipmentTerms();
  bool detailsReady = false;
  String? branchId;
  List<Map<String, dynamic>> branches = [], warehouses = [], products = [];
  final lines = <_IncomingLine>[_IncomingLine()];
  bool loading = true, saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    branchId = widget.initialBranchId;
    _loadRefs();
  }

  @override
  void dispose() {
    invoiceNumber.dispose();
    for (final line in lines) line.dispose();
    super.dispose();
  }

  Map<String, String> productSearchIndex = {};
  void _setProducts(List<Map<String, dynamic>> rows) {
    products = rows.where((p) => _id(p).isNotEmpty).toList();
    productSearchIndex = {
      for (final p in products) _id(p): _receivingSearchText(p),
    };
  }

  Future<Map<String, dynamic>> _productCatalog() async {
    try {
      final body = await api.get('/product/list?no_paginate=1');
      if (_asMapList(body).isNotEmpty) return body;
    } on Exception {
      // The lightweight catalog is also available to receiving staff.
    }
    return api.get('/product/ref');
  }

  Future<void> _loadRefs() async {
    try {
      final values = await Future.wait([
        widget.pi?['review_products'] != null
            ? Future.value(<String, dynamic>{
                'data': widget.pi!['review_products'],
              })
            : _productCatalog(),
        api.get('/branch/list?no_paginate=1'),
        api.get('/warehouse/ref/list'),
      ]);
      if (!mounted) return;
      _setProducts(_asMapList(values[0]));
      branches = _asMapList(values[1]);
      warehouses = _asMapList(values[2]['data']);
      branchId ??= branches.isNotEmpty
          ? (branches.first['id'] ?? branches.first['code'])?.toString()
          : null;
      final pi = widget.pi;
      if (pi != null) {
        shipmentTerms.currency = (pi['currency'] ?? 'нийлүүлэгчийн валют')
            .toString()
            .toUpperCase();
        final terms = pi['pricing_terms'];
        if (terms is _ShipmentTerms) {
          shipmentTerms.inputs.addAll(terms.inputs);
          shipmentTerms.freightBasis = terms.freightBasis;
          shipmentTerms.vat = terms.vat;
        }
        invoiceNumber.text = (pi['invoice_number'] ?? '').toString();
        invoiceDate =
            DateTime.tryParse(pi['invoice_date'].toString()) ?? invoiceDate;
        final refs = <String, List<Map<String, dynamic>>>{};
        for (final v in receivingVariants(pi['review_variants'])) {
          refs.putIfAbsent(v['product_id'].toString(), () => []).add(v);
        }
        for (final r in _asMapList(pi['items'])) {
          final id = r['product_id'] as String;
          refs[id] ??= await loadReceivingVariants(api, id);
          if (!mounted) return;
          final line = _IncomingLine()
            ..productId = id
            ..variants = refs[id]!;
          if (r['chosen_branch']?.toString() == branchId &&
              warehouses.any(
                (w) => _id(w) == r['chosen_warehouse']?.toString(),
              )) {
            line.warehouseId = r['chosen_warehouse'].toString();
          }
          final keys = [r['reference'], r['barcode']]
              .whereType<Object>()
              .map((v) => v.toString().trim().toLowerCase())
              .where((v) => v.isNotEmpty)
              .toSet();
          final matches = line.variants
              .where(
                (v) => [v['sku'], v['barcode'], v['barCode']].any(
                  (code) =>
                      keys.contains(code?.toString().trim().toLowerCase()),
                ),
              )
              .toList();
          final chosen = r['chosen_variant']?.toString();
          if (chosen != null) {
            if (line.variants.any((v) => _id(v) == chosen))
              line.variantId = chosen;
          } else if (matches.length == 1)
            line.variantId = _id(matches.single);
          else if (line.variants.length == 1)
            line.variantId = _id(line.variants.single);
          line.sourcePrice = (r['source_price'] ?? r['unit_cost'] ?? '')
              .toString();
          line.pieces = (r['pieces_per_unit'] ?? 1).toString();
          line.pricePerPiece = r['price_basis'] == 'piece';
          line.quantity.text = (r['quantity'] ?? '').toString();
          line.unitCost.text = pi['currency'].toString().toUpperCase() == 'MNT'
              ? (r['unit_cost'] ?? '').toString()
              : '';
          if (r['applied_cost'] != null) {
            line.unitCost.text = r['applied_cost'];
            line.netPrice.text = r['applied_net'];
            line.grossPrice.text = r['applied_gross'];
          }
          line.lotNumber.text = (r['lot'] ?? '').toString();
          line.expirationDate = DateTime.tryParse(r['expiry'].toString());
          lines.add(line);
        }
        if (lines.length > 1) lines.removeAt(0).dispose();
      }
      final invoice = widget.invoice;
      if (invoice != null) {
        final details = _asMapList(
          await api.get(
            '/in-invoice/stock-detail/list?no_paginate=1&in_invoice_id=${Uri.encodeQueryComponent(invoice['id'].toString())}',
          ),
        );
        if (!mounted) return;
        final first = details.firstOrNull;
        branchId = (first?['branch_id'] ?? invoice['branch_id'])?.toString();
        invoiceNumber.text = (invoice['invoice_number'] ?? '').toString();
        invoiceDate = DateTime.parse(
          (invoice['in_invoice_date'] ??
                  invoice['invoice_date'] ??
                  first?['in_invoice_date'] ??
                  first?['invoice_date'])
              .toString(),
        );
        final refs = <String, List<Map<String, dynamic>>>{};
        for (final row in details) {
          final originalQuantity = receiptOriginalQuantity(row);
          if (originalQuantity == 0) continue;
          final id = row['product_id'].toString();
          refs[id] ??= await loadReceivingVariants(api, id);
          if (!mounted) return;
          final line = _IncomingLine()
            ..productId = id
            ..variantId = (row['product_variant_id'] ?? row['variant_id'])
                ?.toString()
            ..variants = refs[id]!
            ..warehouseId = row['warehouse_id']?.toString();
          line.stockId = row['id']?.toString();
          line.originalProductId = line.productId;
          line.originalVariantId = line.variantId;
          line.originalWarehouseId = line.warehouseId;
          line.includeInStockReport = row['include_in_stock_report'] as bool?;
          line.quantity.text = originalQuantity.toString();
          line.unitCost.text = (row['unit_cost'] ?? 0).toString();
          line.netPrice.text = (row['net_unit_price'] ?? 0).toString();
          line.grossPrice.text = (row['gross_unit_price'] ?? 0).toString();
          line.lotNumber.text = receiptBatchNumber(row);
          final date = DateTime.tryParse(row['expiration_date'].toString());
          line.expirationDate = date != null && date.year > 1 ? date : null;
          lines.add(line);
        }
        if (details.isNotEmpty) lines.removeAt(0).dispose();
      }
      detailsReady = true;
      setState(() => loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = '$e';
        });
      }
    }
  }

  String _label(Map<String, dynamic> m) =>
      ((m['mn_name'] ??
              m['mnName'] ??
              m['name'] ??
              m['title'] ??
              m['barcode'] ??
              '')
          .toString());
  String _id(Map<String, dynamic> m) => (m['id'] ?? m['code'] ?? '').toString();
  List<Map<String, dynamic>>? variantIndex;
  bool picking = false;
  Future<void> _quickReceive() async {
    if (picking || saving) return;
    setState(() => picking = true);
    try {
      variantIndex ??= receivingVariants(
        await api.get('/product/variant/list?no_paginate=1'),
      );
      if (!mounted) return;
      final chosen = await showDialog<List<_ReceiveChoice>>(
        context: context,
        builder: (_) => _ReceivePicker(products, variantIndex!),
      );
      if (!mounted || chosen == null || chosen.isEmpty) return;
      final perProduct = <String, List<Map<String, dynamic>>>{};
      for (final v in variantIndex!) {
        (perProduct[v['product_id'].toString()] ??= []).add(v);
      }
      setState(() {
        for (final choice in chosen) {
          final id = _id(choice.product);
          final first = lines.length == 1 ? lines.first : null;
          final blank =
              first != null &&
              first.productId == null &&
              first.variantId == null &&
              first.warehouseId == null &&
              first.quantity.text == '1' &&
              first.lotNumber.text.isEmpty &&
              first.expirationDate == null &&
              first.unitCost.text == '0' &&
              first.netPrice.text == '0' &&
              first.grossPrice.text == '0';
          final line = blank ? first : _IncomingLine();
          line.productId = id;
          line.variantId = _id(choice.variant);
          line.variants = perProduct[id] ?? [choice.variant];
          line.quantity.text = choice.quantity.toString();
          if (!blank) lines.add(line);
        }
      });
    } catch (e) {
      if (mounted)
        _notice(
          context,
          'Барааны жагсаалтыг ачаалж чадсангүй: $e',
          failed: true,
        );
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> _loadVariants(_IncomingLine line, String productId) async {
    final request = ++line.variantRequest;
    bool current() =>
        mounted &&
        lines.contains(line) &&
        line.productId == productId &&
        line.variantRequest == request;
    setState(() {
      line.loadingVariants = true;
      line.variantFailed = false;
    });
    try {
      final options = await loadReceivingVariants(api, productId);
      if (!current()) return;
      setState(() {
        final previous = line.variantId;
        line.variants = options;
        if (!options.any((v) => _id(v) == previous)) {
          line.variantId = previous == null && options.length == 1
              ? _id(options.single)
              : null;
        }
        line.loadingVariants = false;
      });
    } catch (_) {
      if (current())
        setState(() {
          line.loadingVariants = false;
          line.variantFailed = true;
        });
    }
  }

  Future<void> _editProduct(String id) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _ProductCreateDialog(apiToken: widget.apiToken, editId: id),
    );
    if (saved != true || !mounted) return;
    variantIndex = null;
    try {
      await Future.wait(
        lines
            .where((l) => l.productId == id)
            .map((l) => _loadVariants(l, id))
            .toList(),
      );
      final body = await _productCatalog();
      if (!mounted) return;
      setState(() => _setProducts(_asMapList(body)));
      await widget.onProductSaved();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  double get _grossTotal => lines.fold(
    0,
    (sum, line) =>
        (sum +
        (double.tryParse(line.grossPrice.text) ?? 0) *
            (double.tryParse(line.quantity.text) ?? 0)),
  );
  List<Map<String, dynamic>> _invoiceItems() => buildReceiptItems(
    lines.map(
      (line) => ReceiptLineInput(
        productId: line.productId!,
        variantId: line.variantId!,
        warehouseId: line.warehouseId!,
        placements: [
          if (line.shelfId != null && line.matchingStockId == null)
            {
              'location_id': line.shelfId,
              'quantity': line.quantity.text.trim(),
            },
        ],
        quantity: num.parse(line.quantity.text.trim()),
        unitCost: num.tryParse(line.unitCost.text) ?? 0,
        netPrice: num.tryParse(line.netPrice.text) ?? 0,
        grossPrice: num.tryParse(line.grossPrice.text) ?? 0,
        expirationDate: line.expirationDate == null
            ? null
            : '${line.expirationDate!.toIso8601String().substring(0, 10)} 00:00',
        batchNumber: line.lotNumber.text,
        stockId: line.matchingStockId,
        includeInStockReport: line.includeInStockReport,
      ),
    ),
    branchId: branchId,
  );

  Future<void> _save() async {
    if (saving || !detailsReady) return;
    if (branchId == null || branchId!.isEmpty) {
      setState(() => error = 'Салбар сонгоно уу.');
      return;
    }
    if (widget.pi != null &&
        lines.any((line) => double.tryParse(line.unitCost.text) == null)) {
      setState(
        () => error = 'Импортолсон мөр бүрийн нэгж өртгийг төгрөгөөр оруулж баталгаажуулна уу.',
      );
      return;
    }
    for (final (index, line) in lines.indexed) {
      final quantity = num.tryParse(line.quantity.text.trim());
      final missing = <String>[
        if ((line.productId ?? '').isEmpty) 'бараа',
        if (line.loadingVariants ||
            line.variantFailed ||
            !line.variants.any((v) => _id(v) == line.variantId))
          'хувилбар',
        if ((line.warehouseId ?? '').isEmpty) 'агуулах',
        if (quantity == null || !quantity.isFinite || quantity <= 0)
          'эерэг тоо хэмжээ',
      ];
      if (missing.isNotEmpty) {
        setState(
          () => error = '${index + 1}-р мөр: ${missing.join(', ')} оруулна уу.',
        );
        return;
      }
      for (final field in [line.unitCost, line.netPrice, line.grossPrice]) {
        if (field.text.trim().isEmpty) continue;
        final n = num.tryParse(field.text.trim());
        if (n == null || !n.isFinite || n < 0) {
          setState(
            () => error = '${index + 1}-р мөрийн өртөг, үнийг шалгана уу.',
          );
          return;
        }
      }
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final branch = branchId!;
      final expected = _availableByLocation(
        lines.map(
          (l) => <String, dynamic>{
            'product_id': l.productId,
            'variant_id': l.variantId,
            'warehouse_id': l.warehouseId,
            'quantity': l.quantity.text,
          },
        ),
      );
      final names = [
        _label(branches.firstWhere((b) => _id(b) == branch)),
        ...warehouses
            .where((w) => lines.any((l) => l.warehouseId == _id(w)))
            .map(_label),
      ];
      final payload = <String, dynamic>{
        if (widget.invoice != null) 'id': widget.invoice!['id'],
        'branchId': branchId,
        'invoice_number': invoiceNumber.text.trim(),
        'in_invoice_date':
            '${invoiceDate.year}-${invoiceDate.month.toString().padLeft(2, '0')}-${invoiceDate.day.toString().padLeft(2, '0')}',
        'list': _invoiceItems(),
      };
      Map<_IncomingKey, num>? before;
      if (widget.invoice == null) {
        try {
          before = _availableByLocation(
            await _incomingStocks(
              api,
              branch,
              limit: const Duration(seconds: 8),
            ),
          );
        } catch (_) {
          /* The invoice can still be saved if the stock service is unavailable. */
        }
      }
      if (!mounted) return;
      final response = await api.post('/in-invoice/', payload);
      if (response['status'] != 'success')
        throw const FormatException(
          'Хадгалалт баталгаажаагүй. Дахин илгээхээс өмнө баримтын жагсаалтаа шалгана уу.',
        );
      final id =
          widget.invoice?['id']?.toString() ?? receiptResponseId(response);
      if (mounted)
        Navigator.pop(
          context,
          _IncomingReceipt(
            branch: branch,
            location: names.join(' · '),
            expected: expected,
            reference: payload['invoice_number'].toString(),
            id: id?.toString(),
            before: before,
          ),
        );
    } catch (e) {
      if (mounted) {
        final message =
            e is TimeoutException ||
                e is SocketException ||
                e is http.ClientException
            ? 'Серверийн хариу ирсэнгүй. Дахин хадгалахаас өмнө баримтын жагсаалт, үлдэгдлээ шалгана уу.'
            : e.toString().replaceFirst('Exception: ', '');
        setState(() => error = message);
        _notice(context, message, failed: true);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _dateField(
    String label,
    DateTime? date,
    ValueChanged<DateTime> select,
  ) {
    return InkWell(
      onTap: () async {
        final initial = date ?? DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: initial.year < 2020 ? initial : DateTime(2020),
          lastDate: initial.year >= 2100 ? initial : DateTime(2100),
        );
        if (picked != null && mounted) select(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                date == null
                    ? 'Сонгох'
                    : date.toIso8601String().split('T').first,
              ),
            ),
            const Icon(Icons.calendar_today_outlined, size: 17),
          ],
        ),
      ),
    );
  }

  Widget _variantField(_IncomingLine line) {
    if (line.loadingVariants) return const Text('Хувилбар ачаалж байна…');
    if (line.variantFailed)
      return TextButton.icon(
        icon: const Icon(Icons.refresh),
        label: const Text('Хувилбар дахин ачаалах'),
        onPressed: () => _loadVariants(line, line.productId!),
      );
    if (line.productId != null && line.variants.isEmpty)
      return TextButton.icon(
        icon: const Icon(Icons.add),
        label: const Text('Хувилбар байхгүй · Нэмэх'),
        onPressed: () => _editProduct(line.productId!),
      );
    return _ReferenceDropdown(
      initialValue: line.variantId,
      decoration: const InputDecoration(
        labelText: 'Хувилбар / баркод',
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      hint: line.productId == null ? 'Эхлээд бараа сонгох' : 'Хувилбар сонгох',
      items: [
        for (final v in line.variants)
          DropdownMenuItem(
            value: _id(v),
            child: Text(
              receivingVariantLabel(v),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: line.productId == null
          ? null
          : (v) => setState(() => line.variantId = v),
    );
  }

  Widget _numberField(
    String label,
    TextEditingController controller, {
    bool affectsTotal = false,
  }) => TextField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
    ),
    onChanged: affectsTotal ? (_) => setState(() {}) : null,
  );

  Widget _lineCard(int index, _IncomingLine line) => Card(
    key: ObjectKey(line),
    color: panelColor,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Барааны мөр ${index + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: 'Бараа, хувилбар засах',
                icon: const Icon(Icons.edit_outlined),
                onPressed: line.productId == null
                    ? null
                    : () => _editProduct(line.productId!),
              ),
              IconButton(
                tooltip: 'Мөр устгах',
                icon: const Icon(Icons.delete_outline),
                onPressed: lines.length == 1
                    ? null
                    : () => setState(() => lines.removeAt(index).dispose()),
              ),
            ],
          ),
          _ReceivingProductField(
            products: products,
            searchIndex: productSearchIndex,
            line: line,
            onSelect: (id) {
              setState(() {
                line.productId = id;
                line.variantId = null;
                line.variants = [];
                line.variantFailed = false;
                line.loadingVariants = false;
              });
              if (id != null) _loadVariants(line, id);
            },
          ),
          _ProductFields(
            children: [
              _variantField(line),
              _ReferenceDropdown(
                initialValue: line.warehouseId,
                decoration: const InputDecoration(
                  labelText: 'Агуулах',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                items: [
                  for (final w in warehouses)
                    DropdownMenuItem(
                      value: _id(w),
                      child: Text(_label(w), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() {
                  line.warehouseId = v;
                  line.shelfId = null;
                }),
              ),
              if (line.matchingStockId == null && line.warehouseId != null)
                _ReferenceDropdown(
                  initialValue: line.shelfId ?? '-',
                  decoration: const InputDecoration(labelText: 'Тавиур'),
                  items: [
                    const DropdownMenuItem(
                      value: '-',
                      child: Text('Оноогоогүй'),
                    ),
                    for (final p
                        in (warehouses
                                    .where((w) => _id(w) == line.warehouseId)
                                    .firstOrNull?['locations'] ??
                                [])
                            as List)
                      DropdownMenuItem(
                        value: p['id'] as String,
                        child: Text(p['code']),
                      ),
                  ],
                  onChanged: (v) =>
                      setState(() => line.shelfId = v == '-' ? null : v),
                ),
            ],
          ),
          _ProductFields(
            children: [
              TextField(
                controller: line.lotNumber,
                decoration: const InputDecoration(
                  labelText: 'Лот / цувралын дугаар',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
              ),
              _dateField(
                'Дуусах огноо',
                line.expirationDate,
                (date) => setState(() => line.expirationDate = date),
              ),
            ],
          ),
          _ProductFields(
            children: [
              _numberField('Тоо хэмжээ', line.quantity, affectsTotal: true),
              _numberField('Нэгж өртөг', line.unitCost),
              _numberField('НӨАТ-гүй үнэ', line.netPrice),
              _numberField('НӨАТ-тай үнэ', line.grossPrice, affectsTotal: true),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: SizedBox(
        width: 950,
        height: 750,
        child: loading
            ? const _BusyBar('Нэхэмжлэх ачаалж байна…')
            : AbsorbPointer(
                absorbing: saving,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 18, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.invoice == null
                                  ? 'Орлого нэмэх'
                                  : 'Орлого засах',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(22),
                        children: [
                          _ProductFields(
                            children: [
                              _ReferenceDropdown(
                                initialValue: branchId,
                                decoration: const InputDecoration(
                                  labelText: 'Салбар',
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                ),
                                items: [
                                  for (final b in branches)
                                    DropdownMenuItem(
                                      value: _id(b),
                                      child: Text(
                                        _label(b),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: widget.invoice != null
                                    ? null
                                    : (v) => setState(() => branchId = v),
                              ),
                              _dateField(
                                'Баримтын огноо',
                                invoiceDate,
                                (date) => setState(() => invoiceDate = date),
                              ),
                              TextField(
                                controller: invoiceNumber,
                                decoration: const InputDecoration(
                                  labelText: 'Нэхэмжлэхийн дугаар',
                                  hintText: 'Заавал биш',
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.tonalIcon(
                              onPressed: picking || saving
                                  ? null
                                  : _quickReceive,
                              icon: const Icon(Icons.add_box_outlined),
                              label: Text(
                                picking
                                    ? 'Ачаалж байна…'
                                    : 'Баркод уншуулах / бараа хайж нэмэх',
                              ),
                            ),
                          ),
                          for (final (index, line) in lines.indexed)
                            _lineCard(index, line),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              TextButton.icon(
                                onPressed: () =>
                                    setState(() => lines.add(_IncomingLine())),
                                icon: const Icon(Icons.add),
                                label: const Text('Мөр нэмэх'),
                              ),
                              Text(
                                'Нийт дүн: ₮${_money(_grossTotal)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _ShipmentPricing(
                            lines: lines,
                            terms: shipmentTerms,
                            products: products,
                            onApply: () => setState(() {}),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: saving
                                ? null
                                : () async {
                                    final created = await showDialog<bool>(
                                      context: context,
                                      builder: (_) => _ProductCreateDialog(
                                        apiToken: widget.apiToken,
                                      ),
                                    );
                                    if (created == true) {
                                      variantIndex = null;
                                      await widget.onProductSaved();
                                      final result = await _productCatalog();
                                      if (mounted)
                                        setState(
                                          () =>
                                              _setProducts(_asMapList(result)),
                                        );
                                    }
                                  },
                            icon: const Icon(Icons.add_box_outlined),
                            label: const Text('Шинэ бараа, хувилбар нэмэх'),
                          ),
                        ],
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          error!,
                          style: const TextStyle(color: errorInk),
                        ),
                      ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: OverflowBar(
                        alignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(context),
                            child: const Text('Хаах'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: saving || loading || !detailsReady
                                ? null
                                : _save,
                            child: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Орлогын баримт хадгалах'),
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
