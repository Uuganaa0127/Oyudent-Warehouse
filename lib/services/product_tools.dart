import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'pc_stub.dart' if (dart.library.js_interop) 'pc_web.dart';

/// Local loopback only. Warehouse auth headers never go to the model service.
class ProductTools {
  const ProductTools(this.branch);
  final String branch;
  Uri get endpoint => Uri.base
      .resolve('/warehouse-pc')
      .replace(queryParameters: {if (branch.isNotEmpty) 'branch': branch});
  Future<Map<String, dynamic>> call(
    String action, [
    Map<String, dynamic> fields = const {},
  ]) => _send(
    'application/json',
    utf8.encode(jsonEncode({...fields, 'action': action})),
  );
  Future<Map<String, dynamic>?> open(
    String tool, [
    Map<String, dynamic> payload = const {},
  ]) async {
    final result = await productTool(branch, tool, jsonEncode(payload));
    return result == null ? null : jsonDecode(result) as Map<String, dynamic>;
  }

  Future<String> upload(String filename, Uint8List bytes) async {
    final type = switch (filename.toLowerCase().split('.').last) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    if (bytes.length > 8000000)
      throw const FormatException('8 МБ хүртэлх зураг сонгоно уу.');
    return (await _send(type, bytes))['file'] as String;
  }

  Future<Map<String, dynamic>> _send(String type, List<int> body) async {
    final response = await http
        .post(
          endpoint,
          body: body,
          headers: {'X-Warehouse-PC': '1', 'Content-Type': type},
        )
        .timeout(const Duration(seconds: 130));
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode != 200)
      throw FormatException(
        data['error']?.toString() ?? 'Үйлдэл амжилтгүй боллоо.',
      );
    return data;
  }
}
