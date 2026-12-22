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
  static const double radius = 9;
  const _ProductImage({required this.imageUrl, required this.emoji});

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
  Widget build(BuildContext context) => Container(
    color: inputSurface,
    padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
    child: const DefaultTextStyle(
      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: muted),
      child: Row(
        children: [
          Expanded(flex: 5, child: Text('Бараа / REF')),
          Expanded(flex: 3, child: Text('Нэхэмжлэх №')),
          Expanded(flex: 3, child: Text('Байршил / Лот')),
          SizedBox(
            width: 88,
            child: Text('Үлдэгдэл', textAlign: TextAlign.end),
          ),
          SizedBox(width: 52),
        ],
      ),
    ),
  );
}

class _InventoryRow extends StatelessWidget {
  final _ProductGroup group;
  final num quantity;
  final bool wide;
  final VoidCallback? edit;
  final VoidCallback details;
  const _InventoryRow({
    required this.group,
    required this.quantity,
    required this.wide,
    required this.edit,
    required this.details,
  });
  @override
  Widget build(BuildContext context) {
    final p = group.product;
    final row = p.apiStock ?? const {};
    final refs = _joinFields([
      p.reference,
      if (p.reference != p.barcode) p.barcode,
    ]);
    final place = group.multiple
        ? group.optionsLabel
        : _joinFields([
            row['warehouse_name'],
            row['shelf_label'],
            if (p.lotNumber.isNotEmpty) 'Лот ${p.lotNumber}',
          ]);
    final numbers = group.invoiceNumbers;
    final invoice = numbers.isEmpty ? '—' : numbers.join(' · ');
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          p.name,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: ink,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        if (refs.isNotEmpty)
          Text(
            refs,
            style: const TextStyle(color: muted, fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        if (!wide) ...[
          Text(
            'Нэхэмжлэх № $invoice',
            style: TextStyle(
              fontSize: 13,
              color: numbers.isEmpty ? muted : green,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (place.isNotEmpty)
            Text(place, style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ],
    );
    return InkWell(
      onTap: details,
      child: Padding(
        padding: EdgeInsets.fromLTRB(wide ? 18 : 12, 12, wide ? 16 : 6, 12),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Row(
                children: [
                  if (wide) ...[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: deepSpaceMid,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: p.imageUrl == null
                          ? const Icon(
                              Icons.inventory_2_outlined,
                              size: 21,
                              color: muted,
                            )
                          : _ProductImage(imageUrl: p.imageUrl, emoji: p.emoji),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: summary),
                  const SizedBox(width: 10),
                ],
              ),
            ),
            if (wide) ...[
              Expanded(
                flex: 3,
                child: Tooltip(
                  message: invoice,
                  child: Text(
                    invoice,
                    style: TextStyle(
                      fontSize: 13,
                      color: numbers.isEmpty ? muted : green,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  place.isEmpty ? '—' : place,
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ),
            ],
            SizedBox(
              width: wide ? 88 : 58,
              child: Text(
                _stockText(quantity),
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: quantity <= 0
                      ? muted
                      : quantity <= 5
                      ? warningInk
                      : ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(
              width: wide ? 52 : 42,
              child: IconButton(
                tooltip: 'Бараа засах',
                onPressed: edit,
                icon: const Icon(Icons.edit_outlined, size: 19, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _displayApiDate(dynamic value) {
  final text = value?.toString() ?? '';
  if (text.isEmpty) return '—';
  return text
      .replaceFirst('T', ' ')
      .substring(0, text.length > 16 ? 16 : text.length);
}
