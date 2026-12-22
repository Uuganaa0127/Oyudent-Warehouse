part of '../main.dart';

String _stockText(num quantity) => quantity == quantity.truncate()
    ? quantity.truncate().toString()
    : quantity.toString();

String _optionDescription(Product p) {
  final row = p.apiStock;
  if (row == null) return p.detail;
  return [
    row['color_name'],
    row['size_name'],
    row['weight'],
    row['unit_name'],
    row['warehouse_name'],
    row['shelf_label'],
    if (_invoiceNumber(row).isNotEmpty) 'Нэхэмжлэх № ${_invoiceNumber(row)}',
    if (p.barcode.isNotEmpty) p.barcode,
    if (receiptBatchNumber(row).isNotEmpty) 'Лот: ${receiptBatchNumber(row)}',
    if (row['expiration_date'] != null)
      'Дуусах: ${_displayApiDate(row['expiration_date'])}',
  ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · ');
}

class _StockOptions extends StatefulWidget {
  const _StockOptions({
    required this.group,
    required this.query,
    required this.stockFor,
    this.selectable = true,
  });
  final _ProductGroup group;
  final String query;
  final num Function(Product) stockFor;
  final bool selectable;
  @override
  State<_StockOptions> createState() => _StockOptionsState();
}

class _StockOptionsState extends State<_StockOptions> {
  late String query = widget.query;
  @override
  Widget build(BuildContext context) {
    final matches = widget.group.choices(query.trim().toLowerCase());
    final options = [
      ...matches.where((p) => widget.stockFor(p) > 0),
      ...matches.where((p) => widget.stockFor(p) <= 0),
    ];
    final variants = _ProductGroup.groupRows(
      options,
      _ProductGroup.variantKey,
    ).values.toList();
    return AlertDialog(
      title: Text(widget.group.product.name),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          children: [
            TextFormField(
              initialValue: query,
              decoration: const InputDecoration(
                labelText: 'Хувилбар, агуулах, лот, баркодоор хайх',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            Expanded(
              child: options.isEmpty
                  ? const Center(child: Text('Тохирох сонголт олдсонгүй.'))
                  : ListView.separated(
                      itemCount: variants.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) =>
                          variantTile(variants[i], variants.length == 1),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Хаах'),
        ),
      ],
    );
  }

  String stockLabel(Iterable<Product> lines) =>
      'Үлдэгдэл: ${_stockText(lines.fold<num>(0, (s, p) => s + widget.stockFor(p)))}';

  String warehouseLabel(Product p) {
    final row = p.apiStock;
    final name = row?['warehouse_name'] ?? row?['warehouse_id'] ?? 'Агуулах';
    return [
      row?['scope'] ?? row?['branch_name'],
      name,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
  }

  Widget stockTile(Product p, String title, {bool showWarehouse = false}) {
    final row = p.apiStock;
    final lot = receiptBatchNumber(row);
    final receipt = _invoiceNumber(row ?? const {});
    final detail = [
      if (showWarehouse) warehouseLabel(p),
      if (row?['shelf_label'] != null) row!['shelf_label'],
      if (lot.isNotEmpty) 'Лот: $lot',
      if (row?['expiration_date'] != null)
        'Дуусах: ${_displayApiDate(row?['expiration_date'])}',
      if (receipt.isNotEmpty) 'Нэхэмжлэх № $receipt',
      '${stockLabel([p])} · ₮${_money(p.price.toDouble())}',
    ].join(' · ');
    return ListTile(
      title: Text(title),
      subtitle: Text(detail),
      onTap: widget.selectable ? () => Navigator.pop(context, p) : null,
    );
  }

  Widget variantTile(List<Product> lines, bool onlyVariant) {
    final p = lines.first;
    final row = p.apiStock;
    final title =
        [
              row?['color_name'],
              row?['size_name'],
              row?['weight'],
              row?['unit_name'],
              p.reference,
              p.barcode,
            ]
            .where((s) => s != null && s.toString().trim().isNotEmpty)
            .toSet()
            .join(' · ');
    final label = title.isEmpty ? p.name : title;
    if (lines.length == 1) return stockTile(p, label, showWarehouse: true);
    final locations = _ProductGroup.groupRows(
      lines,
      _ProductGroup.warehouseKey,
    );
    return ExpansionTile(
      key: PageStorageKey(_ProductGroup.variantKey(p)),
      initiallyExpanded: onlyVariant,
      title: Text(label),
      subtitle: Text('${locations.length} агуулах · ${stockLabel(lines)}'),
      childrenPadding: const EdgeInsets.only(left: 16),
      children: [
        for (final entry in locations.entries)
          if (entry.value.length == 1)
            stockTile(entry.value.single, warehouseLabel(entry.value.single))
          else
            ExpansionTile(
              key: PageStorageKey((_ProductGroup.variantKey(p), entry.key)),
              title: Text(warehouseLabel(entry.value.first)),
              subtitle: Text(
                '${entry.value.length} үлдэгдлийн мөр · ${stockLabel(entry.value)}',
              ),
              childrenPadding: const EdgeInsets.only(left: 12),
              children: [
                for (final line in entry.value)
                  stockTile(
                    line,
                    _orderInvoiceId(line.apiStock!) == ''
                        ? 'Орлогын баримтгүй'
                        : 'Орлогын мөр',
                  ),
              ],
            ),
      ],
    );
  }
}

class _ProductImage extends StatelessWidget {
  final String? imageUrl;
  final String emoji;
  final double radius;
  const _ProductImage({
    required this.imageUrl,
    required this.emoji,
    this.radius = 9,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: imageUrl == null
        ? Center(child: Text(emoji, style: const TextStyle(fontSize: 28)))
        : Image.network(
            imageUrl!,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (context, error, stackTrace) => Center(
              child: Text(emoji, style: const TextStyle(fontSize: 28)),
            ),
          ),
  );
}

class _InventoryHeader extends StatelessWidget {
  const _InventoryHeader();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    child: Row(
      children: [
        Expanded(flex: 4, child: Text('БАРАА', style: _tableHead)),
        Expanded(flex: 2, child: Text('ЛАВЛАХ ДУГААР', style: _tableHead)),
        Expanded(flex: 2, child: Text('ЛОТ ДУГААР', style: _tableHead)),
        SizedBox(
          width: 90,
          child: Text(
            'ҮЛДЭГДЭЛ',
            textAlign: TextAlign.right,
            style: _tableHead,
          ),
        ),
      ],
    ),
  );
}

class _InventoryRow extends StatelessWidget {
  final _ProductGroup group;
  Product get product => group.product;
  final num quantity;
  const _InventoryRow({required this.group, required this.quantity});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 650) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(product.name),
        subtitle: Text(
          [
            product.reference,
            group.multiple ? group.optionsLabel : product.lotNumber,
            if (!group.multiple &&
                _invoiceNumber(product.apiStock ?? const {}).isNotEmpty)
              'Нэхэмжлэх № ${_invoiceNumber(product.apiStock!)}',
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        trailing: Text(
          _stockText(quantity),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            height: 42,
            child: _ProductImage(
              imageUrl: product.imageUrl,
              emoji: product.emoji,
              radius: 6,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  group.multiple
                      ? product.categoryName
                      : _joinFields([
                          product.detail,
                          if (_invoiceNumber(product.apiStock ?? const {})
                              .isNotEmpty)
                            'Нэхэмжлэх № ${_invoiceNumber(product.apiStock!)}',
                        ]),
                  style: const TextStyle(color: muted, fontSize: 9),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              group.multiple
                  ? (product.apiStock?['code'] ?? '').toString()
                  : product.reference,
              style: const TextStyle(color: muted, fontSize: 10),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              group.multiple ? group.optionsLabel : product.lotNumber,
              style: const TextStyle(color: muted, fontSize: 10),
            ),
          ),
          SizedBox(
            width: 90,
            child: Text(
              _stockText(quantity),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: quantity <= 5 ? warningInk : ink,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _tableHead = TextStyle(
  fontFamily: 'monospace',
  color: muted,
  fontSize: 9,
  letterSpacing: .8,
  fontWeight: FontWeight.w700,
);

String _displayApiDate(dynamic value) {
  final text = value?.toString() ?? '';
  if (text.isEmpty) return '—';
  return text
      .replaceFirst('T', ' ')
      .substring(0, text.length > 16 ? 16 : text.length);
}
