part of '../main.dart';

class Product {
  final String name, detail, emoji;
  final String reference, lotNumber, barcode;
  final String categoryCode, categoryName;
  final String? imageUrl;
  final int price;
  final num oyudentStock, centechStock;
  final Color tint;
  final Map<String, dynamic>? apiStock;
  String get searchText {
    final source = apiStock ?? const <String, dynamic>{};
    return [
      name,
      detail,
      reference,
      barcode,
      lotNumber,
      categoryName,
      source['name'],
      source['product_name'],
      source['product_display_name'],
      source['product_mn_name'],
      source['mn_name'],
      source['mnName'],
      source['english_name'],
      source['en_name'],
      source['name_en'],
      source['sku'],
      source['code'],
      source['refNumber'],
      source['ref_number'],
      source['reference'],
      source['ref'],
      source['productCode'],
      source['variant_code'],
      source['variantCode'],
      source['barCode'],
      source['product_code'],
      for (final v in _asMapList(source['variants'])) receivingVariantLabel(v),
      source['manufacturer_name'],
      source['supplier_name'],
      source['supplier_code'],
      source['partner_name'],
      source['barcode'],
      source['scope'],
      source['warehouse_name'],
      source['shelf_label'],
      _invoiceNumber(source),
      source['batch_number'],
      source['lot_no'],
      source['note'],
      source['expiration_date'],
      if (_lotExpiry(source).isEmpty) _variantExpiry(source),
      source['size'],
      source['size_name'],
      source['color'],
      source['color_name'],
      source['unit'],
      source['unit_name'],
      source['unitOfMeasure'],
      source['unit_of_measure'],
      source['variant_size'],
      source['variant_color'],
      source['variant_unit'],
    ].whereType<Object>().join(' ').toLowerCase();
  }

  const Product(
    this.name,
    this.detail,
    this.price,
    this.emoji,
    this.tint, {
    required this.reference,
    required this.lotNumber,
    required this.barcode,
    required this.oyudentStock,
    required this.centechStock,
    this.categoryCode = '',
    this.categoryName = '',
    this.imageUrl,
    this.apiStock,
  });

  factory Product.fromApi(Map<String, dynamic> stock) {
    final name =
        (stock['product_display_name'] ??
                stock['product_name'] ??
                stock['product_mn_name'] ??
                stock['name'] ??
                stock['mn_name'] ??
                'Бараа')
            .toString();
    final categoryName = (stock['category_name'] ?? stock['category'] ?? '')
        .toString();
    final categoryCode = (stock['category_code'] ?? stock['categoryCode'] ?? '')
        .toString();
    final size = (stock['size_name'] ?? '').toString();
    final unit = (stock['unit_name'] ?? '').toString();
    final warehouse = (stock['warehouse_name'] ?? '').toString();
    final detail = [
      categoryName,
      size,
      unit,
      warehouse,
      (stock["shelf_label"] ?? "").toString(),
    ].where((part) => part.trim().isNotEmpty).join(' · ');
    final quantity = num.tryParse('${stock['quantity']}') ?? 0;
    return Product(
      name,
      detail.isEmpty ? 'Бараа' : detail,
      _asInt(stock['unit_price'] ?? stock['base_unit_price'] ?? stock['price']),
      '📦',
      deepSpaceMid,
      reference:
          [
            stock['sku'],
            stock['product_code'],
            stock['code'],
            stock['productCode'],
            stock['ref_number'],
            stock['refNumber'],
            stock['reference'],
            stock['ref'],
          ].whereType<String>().where((v) => v.trim().isNotEmpty).firstOrNull ??
          '',
      lotNumber: receiptBatchNumber(stock),
      barcode: (stock['barcode'] ?? '').toString(),
      oyudentStock: quantity,
      centechStock: quantity,
      categoryCode: categoryCode,
      categoryName: categoryName,
      imageUrl: _productImageUrl(
        stock['images'] ??
            stock['image'] ??
            stock['image_path'] ??
            stock['main_image'],
      ),
      apiStock: stock,
    );
  }

  factory Product.fromCatalog(Map<String, dynamic> product) {
    final name =
        (product['name'] ??
                product['mn_name'] ??
                product['product_display_name'] ??
                'Бараа')
            .toString();
    final categoryName = (product['category_name'] ?? '').toString();
    final description = (product['description'] ?? '').toString();
    return Product(
      name,
      description.trim().isEmpty
          ? (categoryName.isEmpty ? 'Энэ салбарт үлдэгдэлгүй' : categoryName)
          : description,
      0,
      '📦',
      deepSpaceMid,
      reference:
          _linkedId([
            product['code'],
            product['sku'],
            product['product_code'],
            product['productCode'],
            product['ref_number'],
            product['refNumber'],
            product['reference'],
            product['ref'],
          ]) ??
          '',
      lotNumber: '',
      barcode: (product['barcode'] ?? '').toString(),
      oyudentStock: 0,
      centechStock: 0,
      categoryCode: (product['category_code'] ?? '').toString(),
      categoryName: categoryName,
      imageUrl: _productImageUrl(
        product['images'] ??
            product['image'] ??
            product['image_path'] ??
            product['main_image'],
      ),
      apiStock: product,
    );
  }
}

String? _productImageUrl(dynamic value) {
  if (value is List) {
    for (final image in value) {
      final resolved = _productImageUrl(image);
      if (resolved != null) return resolved;
    }
    return null;
  }
  if (value is Map) {
    return _productImageUrl(
      value['url'] ??
          value['image_url'] ??
          value['imageUrl'] ??
          value['path'] ??
          value['image_path'] ??
          value['src'],
    );
  }
  final path = value?.toString().trim() ?? '';
  if (path.isEmpty) return null;
  if (path.startsWith('https://') || path.startsWith('http://')) return path;
  if (path.startsWith('//')) return 'https:$path';
  return Uri.parse('https://admin.oyudent.com').resolve(path).toString();
}

int _asInt(dynamic value) => value is num
    ? value.toInt()
    : int.tryParse('$value') ?? (double.tryParse('$value')?.round() ?? 0);

List<Map<String, dynamic>> _asMapList(dynamic value) {
  if (value is List) {
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }
  if (value is Map) {
    for (final key in ['items', 'data', 'rows']) {
      if (value.containsKey(key)) return _asMapList(value[key]);
    }
  }
  return <Map<String, dynamic>>[];
}

Map<String, dynamic> _decodeResponse(http.Response response) {
  try {
    final decoded = jsonDecode(response.body);
    return decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : {'data': decoded};
  } catch (_) {
    return {'message': response.body};
  }
}

String _apiMessage(Map<String, dynamic> body, int statusCode) {
  final errors = body['errors'];
  if (errors is List && errors.isNotEmpty) return errors.first.toString();
  return (body['message'] ??
          body['error'] ??
          'Системийн хүсэлт амжилтгүй ($statusCode)')
      .toString();
}

const _emptyId = '00000000-0000-0000-0000-000000000000';

String? _linkedId(Iterable<Object?> values) {
  for (final value in values) {
    if (value is! String && value is! num) continue;
    final text = value.toString().trim();
    if (text.isNotEmpty && text.toLowerCase() != 'null' && text != _emptyId)
      return text;
  }
  return null;
}

const _receiptIdFields = [
  'in_invoice_id',
  'inInvoiceId',
  'inInvoiceID',
  'invoice_id',
  'invoiceId',
  'invoiceID',
];
const _receiptFields = ['in_invoice', 'inInvoice', 'invoice'];

String? _orderInvoiceId(Map stock) {
  final ids = [
    for (final key in _receiptIdFields) stock[key],
    for (final key in _receiptFields)
      if (stock[key] is Map) stock[key]['id'],
  ];
  return _linkedId(ids) ??
      (ids.any((v) => v?.toString().trim() == _emptyId) ? '' : null);
}

List<String> _searchTerms(String text) => text
    .toLowerCase()
    .trim()
    .split(RegExp(r'\s+'))
    .where((s) => s.isNotEmpty)
    .toList();

class _ProductGroup {
  _ProductGroup(this.lines);
  final List<Product> lines;
  Product get product => lines.first;
  bool get multiple => lines.length > 1;
  late final List<String> invoiceNumbers = lines
      .map((p) => _invoiceNumber(p.apiStock ?? const {}))
      .where((number) => number.isNotEmpty)
      .toSet()
      .toList(growable: false);
  late final branchQuantity = lines.fold<num>(
    0,
    (sum, p) => sum + p.oyudentStock,
  );
  late final _search = {for (final p in lines) p: p.searchText};
  bool matches(String query) {
    final terms = _searchTerms(query);
    return _search.values.any((s) => terms.every(s.contains));
  }

  List<Product> choices(String query) {
    final terms = _searchTerms(query);
    return terms.isEmpty
        ? lines
        : lines.where((p) => terms.every(_search[p]!.contains)).toList();
  }

  static Object variantKey(Product p) {
    final id = p.apiStock?['variant_id']?.toString();
    return id == null || id.isEmpty ? p : id;
  }

  static Object warehouseKey(Product p) {
    final row = p.apiStock;
    final id = row?['warehouse_id'] ?? row?['warehouse_name'];
    return id == null
        ? p
        : ((row?['branch_id'] ?? row?['scope'])?.toString(), id.toString());
  }

  late final String optionsLabel =
      '${lines.map(variantKey).toSet().length} хувилбар · ${lines.map(warehouseKey).toSet().length} агуулах';

  static List<_ProductGroup> byProduct(Iterable<Product> rows) =>
      groupRows(rows, (p) {
        final id = p.apiStock?['product_id'] ?? p.apiStock?['id'];
        return id == null || id.toString().isEmpty ? p : id.toString();
      }).values.map(_ProductGroup.new).toList();

  static Map<Object, List<Product>> groupRows(
    Iterable<Product> rows,
    Object Function(Product) key,
  ) {
    final grouped = <Object, List<Product>>{};
    for (final row in rows) {
      (grouped[key(row)] ??= []).add(row);
    }
    return grouped;
  }
}

List<Product> _mergeWarehouseStock(
  List<_Row> apiCatalog,
  List<_Row> apiStockRows,
) {
  final catalog = {
    for (final item in apiCatalog)
      if (item['id'] != null) item['id'].toString(): item,
  };
  final referenceDates = <(String, String), String>{};
  for (final item in catalog.entries) {
    for (final variant in receivingVariants(
      item.value['variants'],
      productId: item.key,
    )) {
      final date = _variantExpiry(variant);
      if (date.isNotEmpty)
        referenceDates[(item.key, variant['id'].toString())] = date;
    }
  }
  final products = <Product>[];
  final stocked = <String>{};
  for (final stock in apiStockRows) {
    final productId = stock['product_id']?.toString();
    if (productId != null) stocked.add(productId);
    final meta = catalog[productId];
    // A catalogue product ID is never a stock ID.
    final row = <String, dynamic>{...?meta}..remove('id');
    row.addAll(stock);
    final reference = referenceDates[(productId, _countVariantId(stock))];
    if (reference != null && _variantExpiry(stock).isEmpty) {
      row['variant_expiration_date'] = reference;
    }
    products.add(Product.fromApi(row));
  }
  for (final item in apiCatalog) {
    if (stocked.contains(item['id']?.toString())) continue;
    // Shared references are visible in Бараа and Тооллого. They must not
    // inflate branch balances or become stock IDs for posting a count.
    products.add(
      Product.fromCatalog({
        ...item,
        if (item['branch_id'] == null) 'catalog_only': true,
      }),
    );
  }
  return products;
}
