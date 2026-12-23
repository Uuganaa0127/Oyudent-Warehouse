part of '../main.dart';

class ProductsPage extends StatefulWidget {
  final List<_ProductGroup> groups;
  final ProductTools? tools;
  final String warehouse, branch;
  final List<_Row> branches;
  final String apiToken;
  final Future<void> Function() onReload;
  final num Function(Product) stockFor;
  const ProductsPage({
    super.key,
    required this.groups,
    this.tools,
    required this.warehouse,
    required this.branch,
    required this.branches,
    required this.stockFor,
    required this.apiToken,
    required this.onReload,
  });

  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _OfflineProducts extends StatelessWidget {
  const _OfflineProducts();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Бараа · Офлайн'),
      actions: [
        TextButton.icon(
          onPressed: () => openOfflineCount(),
          icon: const Icon(Icons.playlist_add_check),
          label: const Text('CSV тооллого'),
        ),
      ],
    ),
    body: SafeArea(
      child: ProductsPage(
        groups: const [],
        warehouse: 'Энэ компьютер',
        branch: '',
        branches: const [],
        apiToken: '',
        stockFor: (_) => 0,
        onReload: () async {},
      ),
    ),
  );
}

class _ProductsPageState extends State<ProductsPage> {
  final searchController = TextEditingController();
  String query = '';
  bool get offline => widget.apiToken.isEmpty;
  late final tools =
      widget.tools ?? (pcAvailable ? ProductTools(widget.branch) : null);
  _Row? settings;
  List<_Row> drafts = [];
  int approved = 0;
  String? pcError;
  bool loadingPC = false;
  String filter = 'all';
  int refreshId = 0;

  @override
  void initState() {
    super.initState();
    if (tools != null) _refreshPC();
  }

  Future<void> _refreshPC() async {
    final current = ++refreshId;
    setState(() {
      loadingPC = true;
      pcError = null;
    });
    try {
      final data = await tools!.call('products');
      if (!mounted || current != refreshId) return;
      setState(() {
        settings = data['pc'] as _Row;
        approved = (data['approved'] as num?)?.toInt() ?? 0;
        drafts = _asMapList(data['records']);
        if (drafts.isEmpty && filter == 'draft') filter = 'all';
      });
    } catch (e) {
      if (mounted && current == refreshId)
        setState(() => pcError = 'Компьютерын хэрэгслүүд ачаалагдсангүй.');
    } finally {
      if (mounted && current == refreshId) setState(() => loadingPC = false);
    }
  }

  Future<void> _edit({
    String? productId,
    String? draftId,
    bool unassigned = false,
    _Row? suggestion,
  }) async {
    _Row? draft;
    if (draftId != null) {
      try {
        draft = await (unassigned ? const ProductTools('') : tools!).call(
          'draft',
          {'id': draftId},
        );
      } catch (_) {
        if (mounted)
          _notice(
            context,
            'Нооргийг нээж чадсангүй. Жагсаалтыг шинэчилнэ үү.',
            failed: true,
          );
        return;
      }
    }
    if (!mounted) return;
    final live = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProductCreateDialog(
        branch: widget.branch,
        branches: widget.branches,
        apiToken: widget.apiToken,
        boxProducts: widget.groups.expand((g) => g.lines),
        pcDraft: draft,
        suggestion: suggestion,
        editId: productId,
        tools: tools,
        pcSettings: settings,
        unassigned: unassigned,
      ),
    );
    if (!mounted) return;
    if (live == true) {
      await widget.onReload();
      if (!mounted) return;
    }
    if (tools != null) await _refreshPC();
  }

  Future<void> _unassigned() async {
    try {
      final data = await const ProductTools('').call('products');
      if (!mounted) return;
      final rows = _asMapList(data['records']);
      if (rows.isEmpty) {
        _notice(context, 'Салбар сонгоогүй үед хадгалсан ноорог алга.');
        return;
      }
      final id = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Офлайн нооргийг ${widget.warehouse} салбарт нээх'),
          children: [
            for (final r in rows)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, r['id']),
                child: Text(_joinFields([r['title'], r['ref']])),
              ),
          ],
        ),
      );
      if (id != null && mounted) await _edit(draftId: id, unassigned: true);
    } catch (_) {
      if (mounted) _notice(context, 'Офлайн ноорог нээгдсэнгүй.', failed: true);
    }
  }

  Future<void> _extra(String tool) async {
    if (tool == 'excel') {
      final changed = await showDialog<bool>(
        context: context,
        builder: (_) => _ProductBulkImportDialog(
          apiToken: widget.apiToken,
          branch: widget.branch,
          location: widget.warehouse,
        ),
      );
      if (mounted && changed == true) await widget.onReload();
      return;
    }
    if (tool == 'offline') {
      await _unassigned();
      return;
    }
    if (tool == 'settings' ||
        (tool == 'search' && settings?['internet'] != true)) {
      final prefs = await showDialog<_Row>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ProductPreferences(tools: tools!, initial: settings!),
      );
      if (!mounted) return;
      if (prefs != null) setState(() => settings = prefs);
      if (tool == 'settings' || prefs?['internet'] != true) return;
    }
    try {
      final record = await tools!.open(
        tool,
        tool == 'search' ? {'query': query} : const {},
      );
      if (!mounted) return;
      if ((tool == 'brand' || tool == 'search') && record != null) {
        if (record['id'] is String) {
          await _edit(draftId: record['id']);
          return;
        }
        if (record['title'] != null) {
          await _edit(suggestion: record);
          return;
        }
      }
    } catch (_) {
      if (mounted) _notice(context, 'Хэрэгслийг нээж чадсангүй.', failed: true);
    }
    if (mounted) await _refreshPC();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Widget menu() {
    PopupMenuItem<String> item(String value, IconData icon, String title) =>
        PopupMenuItem(
          value: value,
          child: Row(
            children: [
              Icon(icon, size: 19, color: green),
              const SizedBox(width: 12),
              Flexible(child: Text(title)),
            ],
          ),
        );
    return PopupMenuButton<String>(
      tooltip: 'Барааны хэрэгслүүд',
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: _extra,
      itemBuilder: (_) => [
        if (!offline)
          item('excel', Icons.upload_file_outlined, 'Бараа импортлох'),
        if (settings != null) ...[
          if (!offline)
            item(
              'offline',
              Icons.offline_bolt_outlined,
              'Офлайн ноорог оруулах',
            ),
          if (settings!['internet'] == true)
            item('brand', Icons.travel_explore, 'Брэндээр импортлох'),
          item('terms', Icons.menu_book_outlined, 'Нэр томьёо'),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final search = query.toLowerCase();
    final results = widget.groups
        .where((g) => search.isEmpty || g.matches(search))
        .toList();
    final present = results.where((g) => g.branchQuantity > 0).length;
    final filtered = results
        .where(
          (g) => switch (filter) {
            'stock' => g.branchQuantity > 0,
            'empty' => g.branchQuantity <= 0,
            'draft' => false,
            _ => true,
          },
        )
        .toList();
    final pending = drafts
        .where(
          (d) => _searchTerms(search).every(
            [
              d['title'],
              d['mnName'],
              d['ref'],
              d['brand'],
              d['barcode'],
              d['codes'],
            ].whereType<Object>().join(' ').toLowerCase().contains,
          ),
        )
        .toList();
    final local = offline || filter == 'draft' || filter == 'all'
        ? pending
        : <_Row>[];
    return LayoutBuilder(
      builder: (context, limits) {
        final wide = limits.maxWidth >= 780;
        final pad = wide ? 22.0 : 12.0;
        Widget chip(String value, String label, int count) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text('$label  $count'),
            showCheckmark: false,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: filter == value ? green : muted,
            ),
            backgroundColor: panelColor,
            selectedColor: activeSurface,
            selected: filter == value,
            onSelected: (_) => setState(() => filter = value),
          ),
        );
        final create = FilledButton.icon(
          onPressed: offline && settings == null ? null : () => _edit(),
          icon: const Icon(Icons.add, size: 20),
          label: const Text('Бараа нэмэх'),
        );
        final actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [create, if (!offline || settings != null) menu()],
        );
        final searchBox = TextField(
          controller: searchController,
          onChanged: (value) => setState(() => query = value.trim()),
          decoration: InputDecoration(
            hintText: offline
                ? 'Ноорог хайх · Нэр, REF, баркод'
                : wide
                ? 'Нэр, REF, баркод, лот, нэхэмжлэхийн дугаар…'
                : 'Нэр, баркод, нэхэмжлэх…',
            filled: true,
            fillColor: inputSurface,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: query.isNotEmpty
                ? IconButton(
                    tooltip: 'Хайлтыг арилгах',
                    onPressed: () {
                      searchController.clear();
                      setState(() => query = '');
                    },
                    icon: const Icon(Icons.close),
                  )
                : cameraScanAvailable
                ? IconButton(
                    tooltip: 'Камераар код уншуулах',
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: () async {
                      final code = await scanCameraCode();
                      if (!mounted || code == null) return;
                      searchController.text = code;
                      setState(() => query = code);
                    },
                  )
                : null,
          ),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(pad, 6, pad, 12),
          child: Column(
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(child: searchBox),
                    const SizedBox(width: 14),
                    actions,
                  ],
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        offline
                            ? 'Ноорог · ${drafts.length}'
                            : widget.warehouse,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    actions,
                  ],
                ),
                const SizedBox(height: 8),
                searchBox,
              ],
              if (settings != null)
                _ProductActions(
                  prefs: settings!,
                  approved: approved,
                  onTap: _extra,
                ),
              if (pcError != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        pcError!,
                        style: const TextStyle(color: warningInk),
                      ),
                    ),
                    TextButton(
                      onPressed: _refreshPC,
                      child: const Text('Дахин оролдох'),
                    ),
                  ],
                ),
              if (loadingPC) const LinearProgressIndicator(minHeight: 2),
              if (!offline)
                Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          chip('all', 'Бүгд', results.length + pending.length),
                          chip('stock', 'Үлдэгдэлтэй', present),
                          chip(
                            'empty',
                            'Үлдэгдэлгүй',
                            results.length - present,
                          ),
                          if (drafts.isNotEmpty)
                            chip('draft', 'Ноорог', pending.length),
                        ],
                      ),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    'Ноорог энэ компьютерт хадгалагдана. Нэвтэрсний дараа салбараа сонгож бүртгэнэ.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ),
              Expanded(
                child: Material(
                  color: panelColor,
                  shape: _panelShape,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      if (wide && filtered.isNotEmpty) const _InventoryHeader(),
                      Expanded(
                        child: filtered.isEmpty && local.isEmpty
                            ? _ProductEmpty(
                                query: query,
                                offline: offline,
                                allowWeb: settings?['internet'] == true,
                                onSearch: () => _extra('search'),
                              )
                            : ListView.separated(
                                key: ValueKey((widget.branch, filter, query)),
                                itemCount: filtered.length + local.length,
                                separatorBuilder: (_, _) =>
                                    const Divider(height: 1, color: _rule),
                                itemBuilder: (_, index) {
                                  if (index < local.length) {
                                    final r = local[index];
                                    return ListTile(
                                      leading: const Icon(
                                        Icons.edit_note_rounded,
                                        color: green,
                                      ),
                                      title: Text(
                                        r['title'] ?? '',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        _joinFields([
                                          if (r['approved'] != null)
                                            'Сургалтад баталсан'
                                          else
                                            'Ноорог',
                                          r['brand'],
                                          r['ref'],
                                          r['barcode'],
                                        ]),
                                      ),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => _edit(draftId: r['id']),
                                    );
                                  }
                                  final g = filtered[index - local.length],
                                      p = g.product;
                                  final id =
                                      (p.apiStock?['product_id'] ??
                                              p.apiStock?['id'])
                                          ?.toString();
                                  return _InventoryRow(
                                    group: g,
                                    quantity: g.branchQuantity,
                                    wide: wide,
                                    edit: id == null
                                        ? null
                                        : () => _edit(productId: id),
                                    details: () => showDialog<Product>(
                                      context: context,
                                      builder: (_) => _StockOptions(
                                        group: g,
                                        query: query,
                                        stockFor: widget.stockFor,
                                        selectable: false,
                                      ),
                                    ),
                                  );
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
}

class _ProductCreateDialog extends StatefulWidget {
  final String apiToken;
  final String branch;
  final List<_Row> branches;
  final String? editId;
  final String? seedName, seedReference;
  final Iterable<Product>? boxProducts;
  final _BoxRequest? inboxRequest;
  final _Row? pcDraft, suggestion;
  final ProductTools? tools;
  final _Row? pcSettings;
  final bool unassigned;
  final int? requestId;
  final ValueChanged<String>? onCreated;
  const _ProductCreateDialog({
    required this.apiToken,
    required this.branch,
    required this.branches,
    this.editId,
    this.seedName,
    this.seedReference,
    this.boxProducts,
    this.inboxRequest,
    this.pcDraft,
    this.suggestion,
    this.tools,
    this.pcSettings,
    this.unassigned = false,
    this.requestId,
    this.onCreated,
  });
  @override
  State<_ProductCreateDialog> createState() => _ProductCreateDialogState();
}

class _ProductCreateDialogState extends State<_ProductCreateDialog> {
  late final OyudentApi api = OyudentApi(widget.apiToken);
  final name = TextEditingController();
  final mongolianName = TextEditingController();
  final code = TextEditingController();
  final description = TextEditingController();
  final english = TextEditingController(),
      source = TextEditingController(),
      packaging = TextEditingController(),
      dimensions = TextEditingController();
  bool pcBusy = false, approveTranslation = false;
  int suggestionRevision = 0;
  String productURL = '';
  String? pcMessage;
  _Row? generated;
  void _update(VoidCallback change) {
    if (mounted) setState(change);
  }

  final productSearch = TextEditingController();
  final variants = <_NewProductVariant>[_NewProductVariant()];
  Map<String, dynamic>? original;
  PlatformFile? productImage;
  List<Map<String, dynamic>> products = [],
      categories = [],
      suppliers = [],
      units = [],
      colors = [],
      sizes = [];
  String? categoryCode, supplierCode;
  String? selectedExistingProductId;
  bool addVariantToExisting = false;
  bool loading = true, saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    // A review covers the exact text staff read. Moving the caret doesn't
    // change a review, but typing or accepting a new translation does.
    for (final field in [
      name,
      code,
      mongolianName,
      description,
      english,
      source,
      packaging,
      dimensions,
    ]) {
      var before = field.text;
      field.addListener(() {
        if (before == field.text) return;
        before = field.text;
        if (approveTranslation) _update(() => approveTranslation = false);
      });
    }
    name.text = widget.seedName ?? '';
    code.text = widget.seedReference ?? '';
    if (offline) {
      if (widget.pcDraft case final draft?) _applyLocalDraft(draft);
      if (widget.suggestion case final suggestion?)
        _useToolFields(suggestion, 'search');
      loading = false;
    } else {
      _loadReferences();
    }
  }

  @override
  void dispose() {
    name.dispose();
    mongolianName.dispose();
    code.dispose();
    description.dispose();
    english.dispose();
    source.dispose();
    packaging.dispose();
    dimensions.dispose();
    productSearch.dispose();
    for (final v in variants) v.dispose();
    super.dispose();
  }

  Future<PlatformFile?> _pickImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
      final file = result?.files.single;
      if (file == null) return null;
      if (file.bytes == null || file.bytes!.isEmpty) {
        throw const FormatException('Сонгосон зургийг уншиж чадсангүй.');
      }
      return mounted ? file : null;
    } catch (e) {
      if (mounted) setState(() => error = 'Зураг нээж чадсангүй: $e');
      return null;
    }
  }

  String get branchQuery =>
      'branch_id=${Uri.encodeQueryComponent(widget.branch)}';
  bool allowed(Map row) => _matchesBranch(
    row,
    widget.branch,
    refs: widget.branches,
    allowUnscoped: true,
  );
  Future<void> _loadReferences() async {
    try {
      final values = await Future.wait([
        api.get('/ref-data/PRODUCT_CATEGORY?$branchQuery'),
        api.get('/partner/list?no_paginate=1&$branchQuery'),
        api.get('/ref-data/PRODUCT_UNIT?$branchQuery'),
        api.get('/ref-data/PRODUCT_COLOR?$branchQuery'),
        api.get('/ref-data/PRODUCT_SIZE?$branchQuery'),
      ]);
      if (widget.editId != null) {
        final response = await api.get(
          '/product/${Uri.encodeComponent(widget.editId!)}?$branchQuery',
        );
        if (!mounted) return;
        final data = Map<String, dynamic>.from(response['data'] as Map);
        if (data['id']?.toString() != widget.editId ||
            !allowed(data) ||
            !allowed(response))
          throw StateError('Барааг таньж чадсангүй.');
        name.text = data['name'] ?? '';
        mongolianName.text = data['mnName'] ?? '';
        code.text = data['code'] ?? '';
        final copy = ProductDescriptions.read(data);
        description.text = copy.mn;
        english.text = copy.en;
        categoryCode = data['categoryCode'];
        supplierCode = data['supplierCode'];
        variants.removeLast().dispose();
        for (final row in _asMapList(data['variants']).where(allowed)) {
          final variant = _NewProductVariant()..original = row;
          variant.barcode.text = row['barCode'] ?? '';
          variant.weight.text = quantityText(row['weight']);
          variant.colorCode = row['colorCode'];
          variant.sizeCode = row['sizeCode'];
          variant.unitCode = row['unitCode'];
          variants.add(variant);
        }
        if (variants.isEmpty) variants.add(_NewProductVariant());
        original = data;
      }
      if (!mounted) return;
      setState(() {
        categories = _asMapList(values[0]['data']).where(allowed).toList();
        suppliers = _asMapList(values[1]).where(allowed).toList();
        units = _asMapList(values[2]['data']).where(allowed).toList();
        colors = _asMapList(values[3]['data']).where(allowed).toList();
        sizes = _asMapList(values[4]['data']).where(allowed).toList();
        if (widget.pcDraft case final draft?) _applyLocalDraft(draft);
        if (widget.suggestion case final suggestion?)
          _useToolFields(suggestion, 'search');
        if (widget.inboxRequest != null)
          _applyFields(widget.inboxRequest!.fields);
        loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = '$e';
        });
      }
    }
  }

  final unresolved = <String>{};
  bool duplicate = false;

  void _applyLocalDraft(_Row draft) {
    String text(Object? x) => x?.toString().trim() ?? '';
    String? choice(List<_Row> options, Object? value) {
      final key = text(value);
      if (key.isEmpty) return null;
      if (offline) return key;
      final match = options
          .where(
            (option) =>
                allowed(option) &&
                (_codeOf(option) == key ||
                    [
                      'name',
                      'mn_name',
                      'mnName',
                      'english_name',
                      'en_name',
                      'title',
                    ].any(
                      (f) => text(option[f]).toLowerCase() == key.toLowerCase(),
                    )),
          )
          .map(_codeOf)
          .where((v) => v.isNotEmpty)
          .toSet()
          .singleOrNull;
      if (match == null) unresolved.add(key);
      return match;
    }

    final photos = <String, PlatformFile>{};
    PlatformFile? photo(Object? file) {
      final key = text(file);
      if (key.isEmpty) return null;
      if (photos.containsKey(key)) return photos[key];
      final data = draft['images']?[key];
      if (data is! String || data.isEmpty) {
        unresolved.add('зураг');
        return null;
      }
      final bytes = base64Decode(data);
      return photos[key] = PlatformFile(
        name: key,
        size: bytes.length,
        bytes: bytes,
      );
    }

    name.text = text(draft['title']);
    code.text = text(draft['ref']);
    mongolianName.text = text(draft['mnName']);
    description.text = text(draft['mn']);
    english.text = text(draft['en']);
    source.text = text(draft['source']);
    dimensions.text = text(draft['dimensions']);
    packaging.text = text(draft['packaging']);
    productURL = text(draft['url']);
    approveTranslation = !widget.unassigned && draft['approved'] != null;
    categoryCode = choice(
      categories,
      draft['categoryCode'] ?? draft['category'],
    );
    supplierCode = choice(suppliers, draft['supplierCode'] ?? draft['brand']);
    productImage = photo(draft['cover']);
    if (draft['photoWarning'] == true) unresolved.add('зураг');
    final rows = _asMapList(draft['variants']);
    final barcodes = <String>{};
    for (final row
        in rows.isEmpty
            ? <_Row>[
                {'barCode': draft['barcode']},
              ]
            : rows) {
      final v = _NewProductVariant();
      v.barcode.text = text(row['barCode']);
      if (v.barcode.text.isNotEmpty) barcodes.add(v.barcode.text.toLowerCase());
      v.weight.text = quantityText(text(row['weight']));
      v.colorCode = choice(colors, row['colorCode']);
      v.sizeCode = choice(sizes, row['sizeCode']);
      v.unitCode = choice(units, row['unitCode']);
      v.image = photo(row['photoFile']);
      variants.add(v);
    }
    variants.removeAt(0).dispose();
    duplicate = widget.boxProducts!.any(
      (p) =>
          barcodes.contains(p.barcode.trim().toLowerCase()) ||
          (code.text.isNotEmpty &&
              p.reference.trim().toLowerCase() == code.text.toLowerCase()),
    );
  }

  String _codeOf(Map<String, dynamic> item) =>
      (item['code'] ?? item['id'] ?? '').toString();
  String _existingId(Map p) =>
      (p['id'] ?? p['product_id'] ?? p['productId'] ?? '').toString();
  String _nameOf(Map p) => [
    p['mn_name'],
    p['mnName'],
    p['product_mn_name'],
    p['name'],
    p['product_name'],
    p['product_display_name'],
    p['title'],
    _existingId(p),
  ].whereType<String>().firstWhere((s) => s.trim().isNotEmpty);
  String _reference(Map p) =>
      [
            p['code'],
            p['product_code'],
            p['refNumber'],
            p['ref_number'],
            p['reference'],
            p['sku'],
          ]
          .whereType<Object>()
          .map((v) => v.toString())
          .where((s) => s.trim().isNotEmpty)
          .firstOrNull ??
      '';
  bool loadingCatalog = false, catalogReady = false;
  String? catalogError;
  Map<String, String> searchIndex = {};
  Future<void> _loadRegisteredProducts() async {
    if (catalogReady || loadingCatalog) return;
    setState(() {
      loadingCatalog = true;
      catalogError = null;
    });
    try {
      final catalog = _asMapList(
        await api.get('/product/list?no_paginate=1&$branchQuery'),
      );
      final entries = catalog
          .where(allowed)
          .where((p) => _existingId(p).isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() {
        products = entries;
        searchIndex = _indexProducts(entries);
        catalogReady = true;
      });
      // Some list responses keep SKU and barcode only in the variant catalog.
      try {
        final variants = receivingVariants(
          await api.get('/product/variant/list?no_paginate=1&$branchQuery'),
        );
        if (!mounted) return;
        final terms = <String, List<String>>{};
        for (final variant in variants.where(allowed)) {
          final id = variant['product_id'].toString();
          if (searchIndex.containsKey(id))
            (terms[id] ??= []).add(
              receivingVariantLabel(variant).toLowerCase(),
            );
        }
        setState(() {
          for (final entry in terms.entries) {
            searchIndex[entry.key] = [
              searchIndex[entry.key],
              ...entry.value,
            ].join(' ');
          }
        });
      } on Exception {
        // Product-level names, references and embedded variants are already searchable.
      }
    } catch (e) {
      if (mounted)
        setState(() => catalogError = 'Барааны каталогийг ачаалж чадсангүй.');
    } finally {
      if (mounted) setState(() => loadingCatalog = false);
    }
  }

  Map<String, String> _indexProducts(List<Map<String, dynamic>> rows) => {
    for (final p in rows)
      _existingId(p): [
        ...[
          'name',
          'mn_name',
          'mnName',
          'english_name',
          'en_name',
          'name_en',
          'product_name',
          'product_mn_name',
          'product_display_name',
          'supplier_name',
          'sku',
          'barcode',
          'barCode',
          'ref_number',
          'refNumber',
          'reference',
          'code',
          'product_code',
        ].map((k) => p[k]),
        _existingId(p),
        _reference(p),
        for (final v in _asMapList(p['variants'])) receivingVariantLabel(v),
      ].whereType<Object>().join(' ').toLowerCase(),
  };

  Widget _existingProductPicker() {
    final terms = _searchTerms(productSearch.text);
    final matches = products
        .where((p) => terms.every(searchIndex[_existingId(p)]!.contains))
        .toList();
    final chosen = products
        .where((p) => _existingId(p) == selectedExistingProductId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: productSearch,
          enabled: !saving,
          decoration: const InputDecoration(
            labelText: 'Бүртгэлтэй бараа хайх',
            hintText: 'Нэр, лавлах дугаар эсвэл баркод',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (_) => setState(() {
            selectedExistingProductId = null;
            categoryCode = null;
            supplierCode = null;
            error = null;
          }),
          onSubmitted: (_) {
            if (matches.length == 1)
              _selectExistingProduct(_existingId(matches.single));
          },
        ),
        if (loadingCatalog && !catalogReady)
          const LinearProgressIndicator()
        else if (catalogError != null)
          TextButton.icon(
            onPressed: _loadRegisteredProducts,
            icon: const Icon(Icons.refresh),
            label: Text('$catalogError Дахин оролдох'),
          )
        else if (chosen != null)
          ListTile(
            leading: const Icon(Icons.check_circle_outline, color: green),
            title: Text(_nameOf(chosen)),
            subtitle: Text(_reference(chosen)),
          )
        else if (matches.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Тохирох бараа олдсонгүй.'),
          )
        else
          SizedBox(
            height: math.min(164.0, matches.length * 52.0),
            child: ListView.builder(
              primary: false,
              itemExtent: 52,
              itemCount: matches.length,
              itemBuilder: (_, i) {
                final p = matches[i];
                return ListTile(
                  dense: true,
                  title: Text(
                    _nameOf(p),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(_reference(p)),
                  onTap: saving
                      ? null
                      : () => _selectExistingProduct(_existingId(p)),
                );
              },
            ),
          ),
      ],
    );
  }

  BoxValues? requestFields;

  Future<void> _fillFromBox() async {
    final draft = await Navigator.push<_BoxRequest>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _BoxForm(registration: true, products: widget.boxProducts!),
      ),
    );
    if (!mounted || draft == null) return;
    setState(() => _applyFields(draft.fields));
  }

  void _applyFields(BoxValues fields) {
    void fill(TextEditingController c, BoxField f) {
      if (c.text.trim().isEmpty) c.text = fields[f] ?? '';
    }

    // Apply only unambiguous catalogue choices. AI never supplies database IDs.
    String? choice(List<Map<String, dynamic>> options, BoxField f) {
      final wanted = fields[f]?.trim().toLowerCase();
      if (wanted == null) return null;
      return options
          .where(
            (item) =>
                [
                  'name',
                  'mn_name',
                  'mnName',
                  'english_name',
                  'en_name',
                  'title',
                ].any(
                  (key) => item[key]?.toString().trim().toLowerCase() == wanted,
                ),
          )
          .map(_codeOf)
          .where((code) => code.isNotEmpty)
          .toSet()
          .singleOrNull;
    }

    requestFields = fields;
    error = null;
    fill(name, BoxField.name);
    fill(code, BoxField.reference);
    categoryCode ??= choice(categories, BoxField.category);
    supplierCode ??= choice(suppliers, BoxField.manufacturer);
    final v = variants.first;
    fill(v.barcode, BoxField.barcode);
    fill(v.weight, BoxField.weight);
    v.sizeCode ??= choice(sizes, BoxField.size);
    v.colorCode ??= choice(colors, BoxField.color);
    v.unitCode ??= choice(units, BoxField.unit);
  }

  Widget _picker(
    String label,
    List<Map<String, dynamic>> options,
    String? selected,
    ValueChanged<String?> select,
  ) {
    if (offline)
      return TextFormField(
        key: ValueKey((label, suggestionRevision)),
        initialValue: selected,
        decoration: InputDecoration(labelText: label),
        onChanged: select,
      );
    final current = options
        .where((item) => _codeOf(item) == selected)
        .firstOrNull;
    String nameOf(Map<String, dynamic> item) =>
        [
              item['mn_name'],
              item['mnName'],
              item['name'],
              item['title'],
              item['english_name'],
            ]
            .whereType<String>()
            .where((name) => name.trim().isNotEmpty)
            .firstOrNull ??
        '';
    return Autocomplete<Map<String, dynamic>>(
      key: ValueKey((label, requestFields, suggestionRevision)),
      initialValue: TextEditingValue(
        text: current == null ? '' : nameOf(current),
      ),
      displayStringForOption: nameOf,
      optionsBuilder: (text) => options.where(
        (item) =>
            _codeOf(item).isNotEmpty &&
            nameOf(item).isNotEmpty &&
            [
              nameOf(item),
              item['name'],
              item['mn_name'],
              item['mnName'],
              item['english_name'],
              item['en_name'],
            ].whereType<String>().any(
              (name) =>
                  name.toLowerCase().contains(text.text.trim().toLowerCase()),
            ),
      ),
      onSelected: (item) => select(_codeOf(item)),
      fieldViewBuilder: (context, controller, focus, submit) => TextField(
        controller: controller,
        focusNode: focus,
        enabled: !saving,
        decoration: InputDecoration(
          labelText: label,
          hintText: 'Нэрээр хайх',
          prefixIcon: const Icon(Icons.search),
        ),
        onChanged: (_) {
          if (selected != null) select(null);
        },
        onSubmitted: (_) => submit(),
      ),
    );
  }

  Future<void> _selectExistingProduct(String? productId) async {
    setState(() {
      selectedExistingProductId = productId;
      categoryCode = null;
      supplierCode = null;
      error = null;
    });
    if (productId == null) return;
    try {
      final response = await api.get(
        '/product/${Uri.encodeComponent(productId)}?$branchQuery',
      );
      final data = response['data'];
      if (data is Map &&
          allowed(data) &&
          mounted &&
          selectedExistingProductId == productId) {
        setState(() {
          categoryCode = (data['categoryCode'] ?? data['category_code'])
              ?.toString();
          supplierCode = (data['supplierCode'] ?? data['supplier_code'])
              ?.toString();
        });
      }
    } catch (e) {
      if (mounted && selectedExistingProductId == productId)
        setState(() => error = 'Барааны мэдээллийг уншиж чадсангүй: $e');
    }
  }

  Future<void> _generateBarcode(int index) async {
    if ((categoryCode ?? '').isEmpty || (supplierCode ?? '').isEmpty) {
      setState(
        () => error = 'Баркод үүсгэхийн өмнө ангилал, үйлдвэрлэгч сонгоно уу.',
      );
      return;
    }
    try {
      final result = await api.post(
        '/product/variant/barcode/generate?$branchQuery',
        {'supplierCode': supplierCode, 'categoryCode': categoryCode},
      );
      final data = result['data'];
      var barcode = data is Map
          ? (data['barcode'] ?? '').toString()
          : (data ?? '').toString();
      final pieces = barcode.split('-');
      if (pieces.length == 4) {
        final prefix = pieces.take(3).join('-');
        var highest = int.tryParse(pieces.last) ?? 0;
        for (final variant in variants) {
          final existing = variant.barcode.text.trim().split('-');
          if (existing.length == 4 && existing.take(3).join('-') == prefix) {
            final sequence = int.tryParse(existing.last) ?? 0;
            if (sequence > highest) highest = sequence;
          }
        }
        barcode = '$prefix-${(highest + 1).toString().padLeft(5, '0')}';
      }
      if (barcode.isNotEmpty && mounted)
        setState(() => variants[index].barcode.text = barcode);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  bool reviewLocked = false;
  // Product edits must never replay balances or variants from a branch response.
  _Row _productMetadata(_Row data) => Map.of(data)
    ..removeWhere(
      (key, _) => const {
        'variants',
        'warehouseStock',
        'warehouse_stock',
        'warehouseStocks',
        'stocks',
        'stockQuantity',
        'stock_quantity',
      }.contains(key),
    );

  Future<void> _save() async {
    if (localPending || reviewLocked || offline) return;
    if ((!addVariantToExisting && name.text.trim().isEmpty) ||
        (addVariantToExisting && (selectedExistingProductId ?? '').isEmpty) ||
        (categoryCode ?? '').isEmpty ||
        (supplierCode ?? '').isEmpty) {
      setState(
        () => error = addVariantToExisting
            ? 'Хувилбар нэмэхийн өмнө бараа сонгоно уу.'
            : 'Барааны нэр, ангилал, үйлдвэрлэгчийг оруулна уу.',
      );
      return;
    }
    if (approveTranslation &&
        !addVariantToExisting &&
        _trainingError() != null) {
      _notice(context, _trainingError()!, failed: true);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (widget.requestId != null) {
        await api.boxRequests(
          branch: widget.branch,
          id: widget.requestId,
          payload: {'action': 'claim'},
        );
        reviewLocked = true;
        if (!mounted) return;
      }
      for (var i = 0; i < variants.length; i++) {
        if (variants[i].barcode.text.trim().isEmpty) await _generateBarcode(i);
        if (variants[i].barcode.text.trim().isEmpty)
          throw Exception('Хадгалахын өмнө хувилбар бүрд баркод үүсгэнэ үү.');
      }
      var productId = selectedExistingProductId;
      if (!addVariantToExisting) {
        final product = await api.post('/product/?$branchQuery', {
          if (original != null) ..._productMetadata(original!),
          'id': widget.editId ?? '',
          'name': name.text.trim(),
          'mnName': mongolianName.text.trim(),
          'code': code.text.trim(),
          ...ProductDescriptions(
            mn: description.text.trim(),
            en: english.text.trim(),
          ).fields(original),
          'categoryCode': categoryCode,
          'supplierCode': supplierCode,
          if (original == null) 'countryCode': '',
          if (original == null) 'isShowLanding': false,
          if (original == null) 'isPopular': false,
          if (original == null) 'onSale': false,
          if (original == null) 'orderMinimum': 0,
          if (original == null) 'quantityMinimum': 0,
          if (original == null) 'stockQuantity': 0,
          if (original == null) 'endDate': null,
        });
        final data = product['data'];
        productId =
            widget.editId ??
            (data is Map ? data['id']?.toString() : data?.toString());
      }
      if (productId == null || productId.isEmpty)
        throw Exception('Бараа үүссэн боловч системээс дугаар нь ирсэнгүй.');
      if (!addVariantToExisting && productImage != null) {
        await api.uploadImage(
          '/product/image?$branchQuery',
          fields: {'productId': productId},
          image: productImage!,
        );
      }
      for (final variant in variants) {
        final variantResponse = await api.post(
          '/product/variant/?$branchQuery',
          {
            if (variant.original != null)
              ..._productMetadata(variant.original!),
            'productId': productId,
            'id': variant.original?['id'] ?? '',
            'barCode': variant.barcode.text.trim(),
            'weight': variant.weight.text.trim(),
            'colorCode': variant.colorCode ?? '',
            'sizeCode': variant.sizeCode ?? '',
            'unitCode': variant.unitCode ?? '',
            if (variant.original == null) 'warehouseStock': [],
          },
        );
        final variantData = variantResponse['data'];
        final variantId =
            variant.original?['id']?.toString() ??
            (variantData is Map
                ? variantData['id']?.toString()
                : variantData?.toString());
        if (variant.image != null &&
            variantId != null &&
            variantId.isNotEmpty) {
          await api.uploadImage(
            '/product/variant/image?$branchQuery',
            fields: {'productId': productId, 'productVariantId': variantId},
            image: variant.image!,
          );
        }
      }
      if (widget.requestId != null) {
        try {
          await api.boxRequests(
            branch: widget.branch,
            id: widget.requestId,
            payload: {'action': 'complete'},
          );
        } catch (_) {
          if (mounted) {
            _notice(
              context,
              'Бараа хадгалагдсан. Хүсэлтийг жагсаалтаас хаана уу.',
              failed: true,
            );
            Navigator.pop(context, true);
          }
          return;
        }
      }
      String? localWarning;
      if (widget.tools != null) {
        if (approveTranslation && !addVariantToExisting) {
          try {
            await _storeProduct(productId: productId);
          } catch (_) {
            localWarning = 'Бараа бүртгэгдсэн. Сургалтын жишээ хадгалагдсангүй. Давтан бүртгэх хэрэггүй.';
          }
        }
        // An approved branch draft is linked to the live product in the same
        // local transaction. An offline original belongs to a separate folder.
        if (widget.pcDraft != null &&
            (widget.unassigned ||
                !approveTranslation ||
                addVariantToExisting ||
                localWarning != null)) {
          try {
            await (widget.unassigned ? const ProductTools('') : widget.tools!)
                .call('markRegistered', {
                  'id': widget.pcDraft!['id'],
                  'revision': widget.pcDraft!['revision'],
                  'productId': productId,
                });
          } catch (_) {
            localWarning = 'Бараа бүртгэгдсэн. Ноорог хаагдсангүй. Давтан бүртгэх хэрэггүй.';
          }
        }
      }
      widget.onCreated?.call(productId);
      if (mounted) {
        _notice(
          context,
          localWarning ?? 'Бараа, хувилбарууд хадгалагдлаа.',
          failed: localWarning != null,
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString());
        _notice(
          context,
          reviewLocked
              ? 'Бүртгэлийг шалгаад хүсэлтийн жагсаалтаас дахин нээнэ үү.'
              : 'Хадгалж чадсангүй: $e',
          failed: true,
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
    title: Text(
      widget.editId == null ? 'Бараа, хувилбар нэмэх' : 'Бараа, хувилбар засах',
    ),
    content: SizedBox(
      width: 780,
      child: loading
          ? const SizedBox(
              height: 180,
              child: _BusyBar('Барааны мэдээллийг ачаалж байна…'),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pcBusy && ModalRoute.isCurrentOf(context) != false)
                  const LinearProgressIndicator(),
                if (pcMessage != null)
                  Text(
                    pcMessage!,
                    style: const TextStyle(fontSize: 13, color: green),
                  ),
                Flexible(
                  child: AbsorbPointer(
                    absorbing: localPending,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 10,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.pcDraft != null) ...[
                            const Text(
                              'Компьютерын ноорог · Хадгалахын өмнө бараа, зураг, хувилбараа шалгана уу.',
                            ),
                            if (unresolved.isNotEmpty)
                              Text(
                                'Тохирох утгыг шалгана уу · ${unresolved.join(', ')}',
                                style: const TextStyle(color: warningInk),
                              ),
                            if (duplicate)
                              const Text(
                                'Баркод эсвэл лавлах дугаар давхцаж байна. Бүртгэлтэй барааг шалгана уу.',
                                style: TextStyle(color: warningInk),
                              ),
                          ],
                          if (widget.inboxRequest case final request?) ...[
                            Text(
                              [
                                request.branch,
                                request.worker,
                                request.shelf,
                                request.code,
                              ].where((s) => s.isNotEmpty).join(' · '),
                            ),
                            const SizedBox(height: 8),
                            _PhotoGrid(photos: request.photos),
                            if (widget.boxProducts!.any(
                              (p) =>
                                  (p.barcode.isNotEmpty &&
                                      p.barcode ==
                                          request.fields[BoxField.barcode]) ||
                                  (p.reference.isNotEmpty &&
                                      p.reference ==
                                          request.fields[BoxField.reference]) ||
                                  (p.name.isNotEmpty &&
                                      p.name.toLowerCase() ==
                                          request.fields[BoxField.name]
                                              ?.toLowerCase()),
                            ))
                              const Text(
                                'Бүртгэлтэй бараатай таарч байна. Давхардлыг шалгана уу.',
                                style: TextStyle(color: warningInk),
                              ),
                            const SizedBox(height: 10),
                          ],
                          if (!offline &&
                              widget.editId == null &&
                              widget.onCreated == null)
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('Шинэ бараа'),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Хувилбар нэмэх'),
                                ),
                              ],
                              selected: {addVariantToExisting},
                              onSelectionChanged: saving
                                  ? null
                                  : (value) {
                                      setState(() {
                                        addVariantToExisting = value.first;
                                        error = null;
                                      });
                                      if (value.first)
                                        _loadRegisteredProducts();
                                    },
                            ),
                          const SizedBox(height: 14),
                          if (addVariantToExisting)
                            _existingProductPicker()
                          else ...[
                            if (widget.tools != null) _assistance(),
                            if (!offline &&
                                widget.boxProducts != null &&
                                variants.length == 1) ...[
                              if (widget.inboxRequest == null)
                                OutlinedButton.icon(
                                  onPressed: saving ? null : _fillFromBox,
                                  icon: const Icon(
                                    Icons.document_scanner_outlined,
                                  ),
                                  label: const Text('Хүсэлтээс бөглөх'),
                                ),
                              if (requestFields != null)
                                ExpansionTile(
                                  title: const Text('Хүсэлтийн мэдээлэл'),
                                  subtitle: const Text(
                                    'Хоосон талбаруудыг бөглөлөө. Сонголтуудыг шалгана уу. Лот, хугацааг орлого авахдаа оруулна.',
                                  ),
                                  children: [
                                    SelectableText(boxSummary(requestFields!)),
                                  ],
                                ),
                              const SizedBox(height: 10),
                            ],
                            _ProductFields(
                              children: [
                                TextField(
                                  controller: name,
                                  decoration: const InputDecoration(
                                    labelText: 'Барааны нэр *',
                                  ),
                                ),
                                TextField(
                                  controller: mongolianName,
                                  decoration: const InputDecoration(
                                    labelText: 'Монгол нэр',
                                  ),
                                ),
                              ],
                            ),
                            TextField(
                              controller: code,
                              decoration: const InputDecoration(
                                labelText: 'Лавлах дугаар (заавал биш)',
                              ),
                            ),
                            _descriptions(),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: saving
                                    ? null
                                    : () async {
                                        final file = await _pickImage();
                                        if (file != null)
                                          setState(() => productImage = file);
                                      },
                                icon: const Icon(Icons.image_outlined),
                                label: Text(
                                  productImage?.name ?? 'Барааны зураг сонгох',
                                ),
                              ),
                            ),
                            if (productImage?.bytes != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: Image.memory(
                                      productImage!.bytes!,
                                      width: 86,
                                      height: 72,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                              ),
                            _ProductFields(
                              children: [
                                _picker(
                                  'Ангилал',
                                  categories,
                                  categoryCode,
                                  (v) => setState(() => categoryCode = v),
                                ),
                                _picker(
                                  'Үйлдвэрлэгч',
                                  suppliers,
                                  supplierCode,
                                  (v) => setState(() => supplierCode = v),
                                ),
                              ],
                            ),
                          ],
                          if (addVariantToExisting &&
                              selectedExistingProductId != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Баркод үүсгэхэд шаардлагатай ангилал, үйлдвэрлэгчийн мэдээлэл бэлэн.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          ...variants.asMap().entries.map((entry) {
                            final i = entry.key;
                            final variant = entry.value;
                            return Card(
                              key: ObjectKey(variant),
                              color: inputSurface,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Хувилбар ${i + 1}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed:
                                              variant.original != null ||
                                                  variants.length <= 1
                                              ? null
                                              : () => setState(
                                                  () => variants
                                                      .removeAt(i)
                                                      .dispose(),
                                                ),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                          ),
                                        ),
                                      ],
                                    ),
                                    _ProductFields(
                                      children: [
                                        TextField(
                                          controller: variant.barcode,
                                          decoration: InputDecoration(
                                            labelText: 'Хувилбарын баркод',
                                            suffixIcon: offline
                                                ? null
                                                : IconButton(
                                                    onPressed: saving
                                                        ? null
                                                        : () =>
                                                              _generateBarcode(
                                                                i,
                                                              ),
                                                    icon: const Icon(
                                                      Icons.qr_code_2,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        TextField(
                                          controller: variant.weight,
                                          decoration: const InputDecoration(
                                            labelText: 'Хэмжээ / жин',
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (variant.image?.bytes != null)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Image.memory(
                                            variant.image!.bytes!,
                                            width: 72,
                                            height: 64,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton.icon(
                                        onPressed: saving
                                            ? null
                                            : () async {
                                                final file = await _pickImage();
                                                if (file != null) {
                                                  setState(
                                                    () => variant.image = file,
                                                  );
                                                }
                                              },
                                        icon: const Icon(Icons.image_outlined),
                                        label: Text(
                                          variant.image?.name ??
                                              'Хувилбарын зураг сонгох',
                                        ),
                                      ),
                                    ),
                                    _ProductFields(
                                      children: [
                                        _picker(
                                          'Нэгж',
                                          units,
                                          variant.unitCode,
                                          (v) => setState(
                                            () => variant.unitCode = v,
                                          ),
                                        ),
                                        _picker(
                                          'Өнгө',
                                          colors,
                                          variant.colorCode,
                                          (v) => setState(
                                            () => variant.colorCode = v,
                                          ),
                                        ),
                                        _picker(
                                          'Барааны хэмжээ',
                                          sizes,
                                          variant.sizeCode,
                                          (v) => setState(
                                            () => variant.sizeCode = v,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => setState(
                                () => variants.add(_NewProductVariant()),
                              ),
                              icon: const Icon(Icons.add),
                              label: const Text('Хувилбар нэмэх'),
                            ),
                          ),
                          if (error != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                error!,
                                style: const TextStyle(color: errorInk),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    ),
    actions: [
      TextButton(
        onPressed: localPending ? null : () => Navigator.pop(context, false),
        child: const Text('Болих'),
      ),
      if (widget.tools != null &&
          widget.editId == null &&
          !addVariantToExisting)
        TextButton.icon(
          onPressed: localPending || loading ? null : () => _runPC(_saveLocal),
          icon: const Icon(Icons.save_outlined, size: 18),
          label: Text(
            approveTranslation ? 'Баталж хадгалах' : 'Ноорог хадгалах',
          ),
        ),
      if (!offline)
        FilledButton(
          onPressed:
              localPending ||
                  reviewLocked ||
                  loading ||
                  (widget.editId != null && original == null)
              ? null
              : _save,
          child: saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Бараа хадгалах'),
        ),
    ],
  );
}

class _NewProductVariant {
  Map<String, dynamic>? original;
  final barcode = TextEditingController(), weight = TextEditingController();
  String? unitCode, colorCode, sizeCode;
  PlatformFile? image;
  void dispose() {
    barcode.dispose();
    weight.dispose();
  }
}

class _ProductFields extends StatelessWidget {
  final List<Widget> children;
  const _ProductFields({required this.children});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final columns = ((bounds.maxWidth + 12) / 218).floor().clamp(
        1,
        children.length,
      );
      final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 10,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}
