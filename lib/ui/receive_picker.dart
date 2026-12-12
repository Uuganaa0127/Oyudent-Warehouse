part of '../main.dart';

typedef _ReceiveChoice = ({
  Map<String, dynamic> product,
  Map<String, dynamic> variant,
  int quantity,
});

class _ReceivePicker extends StatefulWidget {
  const _ReceivePicker(this.products, this.variants);
  final List<Map<String, dynamic>> products, variants;
  @override
  State<_ReceivePicker> createState() => _ReceivePickerState();
}

class _ReceivePickerState extends State<_ReceivePicker> {
  final input = TextEditingController(), focus = FocusNode();
  final basket = <String, _ReceiveChoice>{};
  late final byProduct = {
    for (final p in widget.products) (p['id'] ?? p['code']).toString(): p,
  };
  late final entries = widget.variants
      .where(
        (v) =>
            v['id'] != null &&
            byProduct.containsKey(v['product_id'].toString()),
      )
      .toList();
  String query = '', message = '';
  String label(Map row) {
    final product = byProduct[row['product_id'].toString()]!;
    return [
      _receivingName(product),
      _receivingReference(product),
      receivingVariantLabel(row),
    ].where((s) => s.isNotEmpty).join(' · ');
  }

  late final index = {
    for (final row in entries)
      row:
          '${_receivingSearchText(byProduct[row['product_id'].toString()]!)} ${receivingVariantLabel(row).toLowerCase()}',
  };
  String keyOf(Map row) => jsonEncode([row['product_id'], row['id']]);
  void add(Map<String, dynamic> row) {
    final key = keyOf(row), product = byProduct[row['product_id'].toString()]!;
    setState(() {
      final count = (basket[key]?.quantity ?? 0) + 1;
      basket[key] = (product: product, variant: row, quantity: count);
      message = '${label(row)} × $count';
      query = '';
      input.clear();
    });
    focus.requestFocus();
  }

  void submit(String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return;
    bool exact(Object? value) => value?.toString().trim().toLowerCase() == q;
    final variants = entries
        .where((r) => [r['barcode'], r['barCode'], r['sku']].any(exact))
        .toList();
    final hits = variants.isNotEmpty
        ? variants
        : entries.where((r) {
            final product = byProduct[r['product_id'].toString()]!;
            return [
              _receivingReference(product),
              product['barcode'],
              product['barCode'],
            ].any(exact);
          }).toList();
    if (hits.length == 1) {
      add(hits.single);
      return;
    }
    setState(
      () => message = hits.isEmpty
          ? 'Жагсаалтаас барааг сонгоно уу.'
          : 'Ижил кодтой хувилбараас сонгоно уу.',
    );
    input.selection = TextSelection(
      baseOffset: 0,
      extentOffset: input.text.length,
    );
    focus.requestFocus();
  }

  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final terms = _searchTerms(query);
    final rows = entries.where((v) => terms.every(index[v]!.contains)).toList();
    return AlertDialog(
      title: const Text('Орлогын бараа сонгох'),
      content: SizedBox(
        width: 600,
        height: 430,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              focusNode: focus,
              controller: input,
              onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
              onSubmitted: submit,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.qr_code_scanner),
                suffixIcon: cameraScanAvailable
                    ? IconButton(
                        tooltip: 'Камераар код уншуулах',
                        icon: const Icon(Icons.camera_alt_outlined),
                        onPressed: () async {
                          final code = await scanCameraCode();
                          if (!mounted || code == null) return;
                          input.text = code;
                          setState(() => query = code.toLowerCase());
                          submit(code);
                        },
                      )
                    : null,
                labelText: 'Нэр, SKU эсвэл баркод',
              ),
            ),
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(message),
              ),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('Тохирох бараа олдсонгүй.'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final row = rows[i],
                            qty = basket[keyOf(row)]?.quantity ?? 0;
                        return ListTile(
                          title: Text(label(row)),
                          onTap: () => add(row),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (qty > 0)
                                IconButton(
                                  icon: const Icon(Icons.remove),
                                  onPressed: () => setState(() {
                                    final key = keyOf(row), item = basket[key]!;
                                    if (qty == 1) {
                                      basket.remove(key);
                                    } else {
                                      basket[key] = (
                                        product: item.product,
                                        variant: item.variant,
                                        quantity: qty - 1,
                                      );
                                    }
                                    message = '';
                                  }),
                                ),
                              Text('× $qty'),
                              const Icon(Icons.add),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Болих'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.add),
          onPressed: basket.isEmpty
              ? null
              : () => Navigator.pop(context, basket.values.toList()),
          label: Text(
            'Нэмэх · ${basket.values.fold<int>(0, (sum, x) => sum + x.quantity)} ш',
          ),
        ),
      ],
    );
  }
}

String _receivingName(Map product) => _receiptText([
  product['mn_name'],
  product['mnName'],
  product['product_mn_name'],
  product['name'],
  product['product_name'],
  product['product_display_name'],
  product['title'],
  product['code'],
  product['id'],
]);

String _receivingReference(Map product) => _receiptText([
  product['code'],
  product['product_code'],
  product['ref_number'],
  product['refNumber'],
  product['reference'],
  product['sku'],
]);

String _receivingSearchText(Map product) => [
  _receivingName(product),
  for (final key in [
    'name',
    'mn_name',
    'mnName',
    'english_name',
    'product_name',
    'product_display_name',
    'code',
    'product_code',
    'ref_number',
    'refNumber',
    'reference',
    'sku',
    'barcode',
    'barCode',
  ])
    product[key],
  for (final variant in _asMapList(product['variants']))
    receivingVariantLabel(variant),
].whereType<Object>().join(' ').toLowerCase();

class _ReceivingProductField extends StatefulWidget {
  const _ReceivingProductField({
    required this.products,
    required this.searchIndex,
    required this.line,
    required this.onSelect,
  });
  final List<Map<String, dynamic>> products;
  final Map<String, String> searchIndex;
  final _IncomingLine line;
  final ValueChanged<String?> onSelect;
  @override
  State<_ReceivingProductField> createState() => _ReceivingProductFieldState();
}

class _ReceivingProductFieldState extends State<_ReceivingProductField> {
  final focus = FocusNode();
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  void select(Map row) {
    focus.unfocus();
    widget.line.productQuery.clear();
    widget.onSelect((row['id'] ?? row['code']).toString());
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    if (line.productId != null) {
      final product = widget.products
          .where((p) => (p['id'] ?? p['code']).toString() == line.productId)
          .firstOrNull;
      return InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Бараа',
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                product == null ? line.productId! : _receivingName(product),
              ),
            ),
            IconButton(
              tooltip: 'Бараа солих',
              icon: const Icon(Icons.search),
              onPressed: () {
                line.productQuery.clear();
                widget.onSelect(null);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) focus.requestFocus();
                });
              },
            ),
          ],
        ),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([focus, line.productQuery]),
      builder: (context, _) {
        final terms = _searchTerms(line.productQuery.text);
        final matches = focus.hasFocus
            ? widget.products.where((p) {
                final text =
                    widget.searchIndex[(p['id'] ?? p['code']).toString()];
                return text != null && terms.every(text.contains);
              }).toList()
            : const <Map<String, dynamic>>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: line.productQuery,
              focusNode: focus,
              decoration: const InputDecoration(
                labelText: 'Бараа хайх',
                hintText: 'Нэр эсвэл лавлах дугаар',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (_) {
                if (matches.length == 1)
                  select(matches.single);
                else
                  focus.requestFocus();
              },
            ),
            if (focus.hasFocus)
              if (matches.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('Тохирох бараа олдсонгүй.'),
                )
              else
                TextFieldTapRegion(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: Material(
                      color: panelColor,
                      child: ListView.builder(
                        primary: false,
                        shrinkWrap: true,
                        itemCount: matches.length,
                        itemBuilder: (_, i) {
                          final p = matches[i], ref = _receivingReference(p);
                          return ListTile(
                            dense: true,
                            title: Text(_receivingName(p)),
                            subtitle: ref.isEmpty ? null : Text(ref),
                            onTap: () => select(p),
                          );
                        },
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
