part of '../main.dart';

class ProductsPage extends StatefulWidget {
  final List<_ProductGroup> groups;
  final Future<String?> Function(bool signedIn)? openWorkspace;
  final String warehouse, branch;
  final List<_Row> branches;
  final String apiToken;
  final Future<void> Function() onReload;
  final num Function(Product) stockFor;
  const ProductsPage({
    super.key,
    required this.groups,
    this.openWorkspace,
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

class _ProductsPageState extends State<ProductsPage> {
  final searchController = TextEditingController();
  String query = '';
  bool openingWorkspace = false;

  Future<void> _workspace() async {
    if (openingWorkspace) return;
    setState(() => openingWorkspace = true);
    final branch = widget.branch;
    final token = widget.apiToken;
    try {
      final id = await (widget.openWorkspace ?? openPC)(token.isNotEmpty);
      if (!mounted || id == null || token.isEmpty) return;
      if (!RegExp(r'^[a-zA-Z0-9_-]{1,96}$').hasMatch(id))
        throw const FormatException();
      final result = await http
          .post(
            Uri.base
                .resolve('/warehouse-pc')
                .replace(queryParameters: {'draft': id}),
            headers: {'X-Warehouse-PC': '1'},
          )
          .timeout(const Duration(seconds: 30));
      if (result.statusCode != 200) throw const FormatException();
      final draft = jsonDecode(utf8.decode(result.bodyBytes)) as _Row;
      if (!mounted || widget.branch != branch || widget.apiToken != token)
        return;
      final created = await showDialog<bool>(
        context: context,
        builder: (_) => _ProductCreateDialog(
          branch: branch,
          branches: widget.branches,
          apiToken: token,
          boxProducts: widget.groups.expand((g) => g.lines),
          pcDraft: draft,
        ),
      );
      if (created == true && mounted) await widget.onReload();
    } catch (_) {
      if (mounted)
        _notice(
          context,
          'Нооргийг нээж чадсангүй. Warehouse AI цэснээс дахин сонгоно уу.',
          failed: true,
        );
    } finally {
      if (mounted) setState(() => openingWorkspace = false);
    }
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.groups
        .where((g) => g.matches(query.toLowerCase()))
        .toList();
    return Column(
      children: [
        _TopBar(
          title: 'Бараа',
          subtitle: widget.warehouse,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pcAvailable || widget.openWorkspace != null) ...[
                OutlinedButton.icon(
                  onPressed: openingWorkspace ? null : _workspace,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                  label: const Text('Warehouse AI'),
                ),
                const SizedBox(width: 8),
              ],
              OutlinedButton.icon(
                onPressed: widget.apiToken.isEmpty
                    ? null
                    : () async {
                        final created = await showDialog<bool>(
                          context: context,
                          builder: (_) => _ProductCreateDialog(
                            branch: widget.branch,
                            branches: widget.branches,
                            apiToken: widget.apiToken,
                            boxProducts: widget.groups.expand((g) => g.lines),
                          ),
                        );
                        if (created == true) await widget.onReload();
                      },
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Бараа нэмэх'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) =>
                      _ProductBulkImportDialog(apiToken: widget.apiToken),
                ),
                icon: const Icon(Icons.upload_file_outlined, size: 17),
                label: const Text('Бараа импортлох'),
                style: FilledButton.styleFrom(
                  backgroundColor: green,
                  foregroundColor: deepSpace,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(26, 26, 26, 0),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Агуулахын бараа',
                            style: TextStyle(
                              color: ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${filtered.length} бараа',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: searchController,
                            onChanged: (value) =>
                                setState(() => query = value.trim()),
                            decoration: InputDecoration(
                              hintText: 'Монгол, англи нэр, лавлах дугаар, баркод, үйлдвэрлэгчээр хайх…',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Хайлтыг арилгах',
                                      onPressed: () {
                                        searchController.clear();
                                        setState(() => query = '');
                                      },
                                      icon: const Icon(Icons.close),
                                    ),
                            ),
                          ),
                        ),
                        if (cameraScanAvailable)
                          IconButton(
                            tooltip: 'Камераар код уншуулах',
                            icon: const Icon(Icons.qr_code_scanner),
                            onPressed: () async {
                              final code = await scanCameraCode();
                              if (!mounted || code == null) return;
                              searchController.text = code;
                              setState(() => query = code);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (MediaQuery.sizeOf(context).width >= 650)
                      const _InventoryHeader(),
                    const Divider(height: 1),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (_, index) {
                    final group = filtered[index];
                    final product = group.product;
                    return Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: group.multiple
                                ? () => showDialog<Product>(
                                    context: context,
                                    builder: (_) => _StockOptions(
                                      group: group,
                                      query: query,
                                      stockFor: widget.stockFor,
                                      selectable: false,
                                    ),
                                  )
                                : null,
                            child: _InventoryRow(
                              group: group,
                              quantity: product.apiStock == null
                                  ? widget.stockFor(product)
                                  : group.branchQuantity,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Бараа засах',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: product.apiStock == null
                              ? null
                              : () async {
                                  final id =
                                      product.apiStock!['product_id'] ??
                                      product.apiStock!['id'];
                                  if (id == null) return;
                                  if (await showDialog<bool>(
                                        context: context,
                                        builder: (_) => _ProductCreateDialog(
                                          branch: widget.branch,
                                          branches: widget.branches,
                                          apiToken: widget.apiToken,
                                          editId: id.toString(),
                                        ),
                                      ) ==
                                      true)
                                    await widget.onReload();
                                },
                        ),
                      ],
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Center(
                    child: Text(
                      query.isEmpty
                          ? 'Монгол, англи нэр, лавлах дугаар, баркод эсвэл үйлдвэрлэгчээр хайна уу'
                          : '«$query» хайлтаар ${filtered.length} бараа олдлоо',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
  final _Row? pcDraft;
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
    name.text = widget.seedName ?? '';
    code.text = widget.seedReference ?? '';
    _loadReferences();
  }

  @override
  void dispose() {
    name.dispose();
    mongolianName.dispose();
    code.dispose();
    description.dispose();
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
        api.get('/ref-data/PRODUCT_CATEGORY'),
        api.get('/partner/list?no_paginate=1'),
        api.get('/ref-data/PRODUCT_UNIT'),
        api.get('/ref-data/PRODUCT_COLOR'),
        api.get('/ref-data/PRODUCT_SIZE'),
      ]);
      if (widget.editId != null) {
        final response = await api.get(
          '/product/${Uri.encodeComponent(widget.editId!)}?$branchQuery',
        );
        if (!mounted) return;
        final data = Map<String, dynamic>.from(response['data'] as Map);
        if (data['id']?.toString() != widget.editId ||
            !allowed(data) ||
            !_asMapList(data['variants']).every(allowed))
          throw StateError('Барааг таньж чадсангүй.');
        name.text = data['name'] ?? '';
        mongolianName.text = data['mnName'] ?? '';
        code.text = data['code'] ?? '';
        description.text = data['description'] ?? '';
        categoryCode = data['categoryCode'];
        supplierCode = data['supplierCode'];
        variants.removeLast().dispose();
        for (final row in _asMapList(data['variants'])) {
          final variant = _NewProductVariant()..original = row;
          variant.barcode.text = row['barCode'] ?? '';
          variant.weight.text = (row['weight'] ?? '').toString();
          variant.colorCode = row['colorCode'];
          variant.sizeCode = row['sizeCode'];
          variant.unitCode = row['unitCode'];
          variants.add(variant);
        }
        original = data;
      }
      if (!mounted) return;
      setState(() {
        categories = _asMapList(values[0]['data']);
        suppliers = _asMapList(values[1]);
        units = _asMapList(values[2]['data']);
        colors = _asMapList(values[3]['data']);
        sizes = _asMapList(values[4]['data']);
        if (widget.pcDraft case final draft?) _applyLocalDraft(draft);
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
    description.text = [
      draft['mn'],
      draft['en'],
    ].map(text).where((s) => s.isNotEmpty).toSet().join('\n\n');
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
      v.weight.text = text(row['weight']);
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
      key: ValueKey((label, requestFields)),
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
      final result = await api.post('/product/variant/barcode/generate', {
        'supplierCode': supplierCode,
        'categoryCode': categoryCode,
      });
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
  Future<void> _save() async {
    if (saving || reviewLocked) return;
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
        final product = await api.post('/product/', {
          ...?original,
          'id': widget.editId ?? '',
          'name': name.text.trim(),
          'mnName': mongolianName.text.trim(),
          'code': code.text.trim(),
          'description': description.text.trim(),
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
          '/product/image',
          fields: {'productId': productId},
          image: productImage!,
        );
      }
      for (final variant in variants) {
        final variantResponse = await api.post('/product/variant/', {
          ...?variant.original,
          'productId': productId,
          'id': variant.original?['id'] ?? '',
          'barCode': variant.barcode.text.trim(),
          'weight': variant.weight.text.trim(),
          'colorCode': variant.colorCode ?? '',
          'sizeCode': variant.sizeCode ?? '',
          'unitCode': variant.unitCode ?? '',
          'warehouseStock': variant.original?['warehouseStock'] ?? [],
        });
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
            '/product/variant/image',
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
      widget.onCreated?.call(productId);
      if (mounted) {
        _notice(context, 'Бараа, хувилбарууд хадгалагдлаа.');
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
      width: 720,
      child: loading
          ? const SizedBox(
              height: 180,
              child: _BusyBar('Барааны мэдээллийг ачаалж байна…'),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.pcDraft != null) ...[
                    const Text(
                      'Warehouse AI · Энэ компьютерын ноорог. Хадгалахаасаа өмнө бараа, зураг, хувилбараа шалгана уу.',
                    ),
                    for (final (label, field) in const [
                      ('Савлагаа', 'packaging'),
                      ('Хэмжээ', 'dimensions'),
                    ])
                      if ((widget.pcDraft![field] ?? '').toString().isNotEmpty)
                        Text('$label · ${widget.pcDraft![field]}'),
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
                              p.barcode == request.fields[BoxField.barcode]) ||
                          (p.reference.isNotEmpty &&
                              p.reference ==
                                  request.fields[BoxField.reference]) ||
                          (p.name.isNotEmpty &&
                              p.name.toLowerCase() ==
                                  request.fields[BoxField.name]?.toLowerCase()),
                    ))
                      const Text(
                        'Бүртгэлтэй бараатай таарч байна. Давхардлыг шалгана уу.',
                        style: TextStyle(color: warningInk),
                      ),
                    const SizedBox(height: 10),
                  ],
                  if (widget.editId == null && widget.onCreated == null)
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text('Шинэ бараа үүсгэх'),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text('Бүртгэлтэй бараанд хувилбар нэмэх'),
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
                              if (value.first) _loadRegisteredProducts();
                            },
                    ),
                  const SizedBox(height: 14),
                  if (addVariantToExisting)
                    _existingProductPicker()
                  else ...[
                    if (widget.boxProducts != null && variants.length == 1) ...[
                      if (widget.inboxRequest == null)
                        OutlinedButton.icon(
                          onPressed: saving ? null : _fillFromBox,
                          icon: const Icon(Icons.document_scanner_outlined),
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
                    TextField(
                      controller: code,
                      decoration: const InputDecoration(
                        labelText: 'Лавлах дугаар (заавал биш)',
                      ),
                    ),
                    TextField(
                      controller: description,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Тайлбар'),
                    ),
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
                  if (addVariantToExisting && selectedExistingProductId != null)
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
                                          () => variants.removeAt(i).dispose(),
                                        ),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                            _ProductFields(
                              children: [
                                TextField(
                                  controller: variant.barcode,
                                  decoration: InputDecoration(
                                    labelText: 'Хувилбарын баркод',
                                    suffixIcon: IconButton(
                                      onPressed: saving
                                          ? null
                                          : () => _generateBarcode(i),
                                      icon: const Icon(Icons.qr_code_2),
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
                                  borderRadius: BorderRadius.circular(12),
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
                                          setState(() => variant.image = file);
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
                                  (v) => setState(() => variant.unitCode = v),
                                ),
                                _picker(
                                  'Өнгө',
                                  colors,
                                  variant.colorCode,
                                  (v) => setState(() => variant.colorCode = v),
                                ),
                                _picker(
                                  'Барааны хэмжээ',
                                  sizes,
                                  variant.sizeCode,
                                  (v) => setState(() => variant.sizeCode = v),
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
                      onPressed: () =>
                          setState(() => variants.add(_NewProductVariant())),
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
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context, false),
        child: const Text('Болих'),
      ),
      FilledButton(
        onPressed:
            saving ||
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
