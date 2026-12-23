part of '../main.dart';

String _stockText(num quantity) => quantity == quantity.truncate()
    ? quantity.truncate().toString()
    : quantity.toString();

String _optionExpiry(Map? row) {
  final date = _lotExpiry(row);
  if (date.isNotEmpty) return _expiryCaption(date);
  final reference = _variantExpiry(row);
  return reference.isNotEmpty
      ? 'Хувилбарын дуусах огноо · $reference'
      : _expiryCaption('');
}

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
    _optionExpiry(row),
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
      _optionExpiry(row),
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
              row?['variant_name'] ?? row?['variantName'],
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
    final dates = lines.map((line) => _optionExpiry(line.apiStock)).toSet();
    return ExpansionTile(
      key: PageStorageKey(_ProductGroup.variantKey(p)),
      initiallyExpanded: onlyVariant,
      title: Text(label),
      subtitle: Text(
        _joinFields([
          '${locations.length} агуулах',
          stockLabel(lines),
          if (dates.length == 1)
            dates.single
          else
            'Дуусах огноог лот бүрээр харах',
        ]),
      ),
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

/// All four actions remain visible on a narrow screen. A status dot and
/// explicit on/off label distinguish the device model from web access.
class _ProductActions extends StatelessWidget {
  const _ProductActions({
    required this.prefs,
    required this.approved,
    required this.onTap,
  });
  final _Row prefs;
  final int approved;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 615;
      final mini = box.maxWidth < 430;
      Widget action(
        String key,
        String label,
        IconData icon,
        Color color, {
        String? status,
        bool? enabled,
      }) {
        final tint = enabled == false ? muted : color;
        final badge = Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(icon, size: compact ? 19 : 21, color: tint),
            if (enabled != null)
              Positioned(
                right: -3,
                top: -2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: enabled ? color : lineColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: panelColor),
                  ),
                ),
              ),
          ],
        );
        return Expanded(
          child: Tooltip(
            message: status == null ? label : '$label · $status',
            child: InkWell(
              key: ValueKey('product-$key'),
              onTap: () => onTap(key),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: compact ? 8 : 11,
                  horizontal: mini ? 1 : 6,
                ),
                child: Flex(
                  direction: compact ? Axis.vertical : Axis.horizontal,
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    badge,
                    SizedBox(width: compact ? 0 : 10, height: compact ? 5 : 0),
                    Flexible(
                      fit: FlexFit.loose,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: compact
                            ? CrossAxisAlignment.center
                            : CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: ink,
                              fontSize: mini ? 11.5 : 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (status != null)
                            Text(
                              status,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: mini ? 10.5 : 11.5,
                                color: tint,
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

      final ai = prefs['ai'] == true, web = prefs['internet'] == true;
      return Container(
        margin: const EdgeInsets.only(top: 10, bottom: 2),
        decoration: BoxDecoration(
          color: panelColor,
          border: Border.all(color: lineColor),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            action(
              'settings',
              'PC AI',
              Icons.memory_rounded,
              green,
              enabled: ai,
              status: ai ? 'Асаалттай' : 'Унтраалттай',
            ),
            const _ToolSeparator(),
            action(
              'search',
              'Вэб хайлт',
              Icons.travel_explore,
              aquaGlow,
              enabled: web,
              status: web ? 'Асаалттай' : 'Унтраалттай',
            ),
            const _ToolSeparator(),
            action(
              'learning',
              'AI сургалт',
              Icons.school_outlined,
              violet,
              status: mini ? 'Засвар' : 'Засвар ба түүх',
            ),
            const _ToolSeparator(),
            action(
              'export',
              'Экспорт',
              Icons.file_download_outlined,
              green,
              status: mini ? '$approved жишээ' : '$approved баталсан жишээ',
            ),
          ],
        ),
      );
    },
  );
}

class _ToolSeparator extends StatelessWidget {
  const _ToolSeparator();
  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 28,
    child: VerticalDivider(width: 1, color: lineColor),
  );
}

class _ProductEmpty extends StatelessWidget {
  const _ProductEmpty({
    required this.query,
    required this.offline,
    required this.allowWeb,
    required this.onSearch,
  });
  final String query;
  final bool offline, allowWeb;
  final VoidCallback onSearch;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: activeSurface,
              border: Border.all(color: green.withValues(alpha: .28)),
            ),
            child: Icon(
              query.isEmpty ? Icons.inventory_2_outlined : Icons.search_off,
              size: 32,
              color: green,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            query.isNotEmpty
                ? 'Тохирох бараа олдсонгүй.'
                : offline
                ? 'Хадгалсан ноорог алга.'
                : 'Энэ шүүлтэд тохирох бараа алга.',
            style: const TextStyle(
              color: ink,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
          if (query.isEmpty && offline) ...[
            const SizedBox(height: 7),
            const Text(
              'Бараа нэмэх товчоор эхэлнэ үү. Зураг эсвэл эх бичвэр ашиглаж болно.',
              style: TextStyle(color: muted, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
          if (allowWeb && query.isNotEmpty) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onSearch,
              icon: const Icon(Icons.travel_explore, size: 18),
              label: const Text('Вэбээс хайх'),
            ),
          ],
        ],
      ),
    ),
  );
}
