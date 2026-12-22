import 'oyudent_api.dart';

String _field(Map row, List<String> keys) {
  for (final key in keys) {
    final value = row[key];
    if (value is String || value is num) {
      final text = value.toString().trim();
      if (text.isNotEmpty) return text;
    }
  }
  return '';
}

List<Map<String, dynamic>> receivingVariants(
  dynamic body, {
  String? productId,
}) {
  while (body is Map) {
    final key = [
      'variants',
      'items',
      'rows',
      'data',
      'list',
    ].where(body.containsKey).firstOrNull;
    if (key == null) return [];
    body = body[key];
  }
  if (body is! List) return [];
  final seen = <(String, String)>{};
  final result = <Map<String, dynamic>>[];
  for (final row in body.whereType<Map>()) {
    final id = _field(row, [
      'product_variant_id',
      'variant_id',
      'variantId',
      'productVariantId',
      'id',
    ]);
    final parent = _field(row, ['product_id', 'productId']);
    final owner = parent.isEmpty ? productId ?? '' : parent;
    if (id.isEmpty ||
        owner.isEmpty ||
        (productId != null && owner != productId) ||
        !seen.add((owner, id)))
      continue;
    result.add({
      ...Map<String, dynamic>.from(row),
      'id': id,
      'product_id': owner,
    });
  }
  return result;
}

String receivingVariantLabel(Map row) {
  final parts = {
    for (final keys in [
      ['variant_name', 'variantName', 'name'],
      ['size_name', 'sizeName', 'size', 'sizeCode', 'size_code'],
      ['color_name', 'colorName', 'color', 'colorCode', 'color_code'],
      ['unit_name', 'unitName', 'unit', 'unitCode', 'unit_code'],
      ['weight'],
      ['sku'],
      ['barcode', 'barCode'],
    ])
      _field(row, keys),
  }..remove('');
  return parts.isEmpty ? 'Хувилбар ${row['id']}' : parts.join(' · ');
}

Future<List<Map<String, dynamic>>> loadReceivingVariants(
  OyudentApi api,
  String productId, {
  required String branch,
}) async {
  final scope = 'branch_id=${Uri.encodeQueryComponent(branch)}';
  try {
    final body = await api.get(
      '/product/variant/list?no_paginate=1&product_id=${Uri.encodeQueryComponent(productId)}&$scope',
    );
    final options = receivingVariants(body, productId: productId);
    if (options.isNotEmpty) return options;
  } on Exception {
    // The product editor also exposes the variants through product details.
  }
  final response = await api.get(
    '/product/${Uri.encodeComponent(productId)}?$scope',
  );
  final data = response['data'];
  if (data is! Map ||
      data['id']?.toString() != productId ||
      data['variants'] is! List) {
    throw const FormatException('Барааны хувилбаруудыг ачаалж чадсангүй.');
  }
  return receivingVariants(data['variants'], productId: productId);
}
