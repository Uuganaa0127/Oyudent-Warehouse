import 'dart:convert';

import 'timed_http.dart';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

/// Small authenticated client for the Oyudent admin API.
/// Screens keep form state; all network details and response checks live here.
class OyudentApi {
  OyudentApi(this.token);

  static const warehouseServer = bool.fromEnvironment('WAREHOUSE_SERVER');
  static final baseUrl = warehouseServer
      ? Uri.base.resolve('/warehouse-api').toString()
      : 'https://api.oyudent.com/admin/api/v1';
  Future<Map<String, dynamic>> counts(
    String branch, {
    String? id,
    List<Map<String, dynamic>>? rows,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/warehouse/counts',
    ).replace(queryParameters: {'branch_id': branch, if (id != null) 'id': id});
    final request = rows == null
        ? http.get(uri, headers: _headers)
        : http.post(uri, headers: _headers, body: jsonEncode(rows));
    return _checked(await request.timeout(const Duration(seconds: 60)));
  }

  static const inboxEnabled = bool.fromEnvironment(
    'WAREHOUSE_INBOX',
    defaultValue: warehouseServer,
  );
  Future<Map<String, dynamic>> boxRequests({
    String? branch,
    int? id,
    Map<String, dynamic>? payload,
  }) async {
    if (!inboxEnabled) throw UnsupportedError('Warehouse inbox required');
    final uri = Uri.base
        .resolve('/warehouse-api/box-requests')
        .replace(
          queryParameters: {
            if (id != null) 'id': id.toString(),
            if (branch != null) 'branch_id': branch,
          },
        );
    final response = await timedHttp(
      'Барааны хүсэлт',
      const Duration(seconds: 95),
      (client) => payload == null
          ? client.get(uri, headers: _headers)
          : client.post(uri, headers: _headers, body: jsonEncode(payload)),
    );
    final data = _checked(response)['data'];
    if (data is! Map<String, dynamic>) throw const FormatException();
    return data;
  }

  final String token;

  Map<String, String> get _headers => {
    if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  Future<Map<String, dynamic>> get(
    String path, {
    String stage = 'Оюудентийн мэдээллийг ачаалж байна',
    Duration limit = const Duration(seconds: 30),
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    Future<Map<String, dynamic>> read(Uri target) async => _checked(
      await timedHttp(
        stage,
        limit,
        (client) => client.get(target, headers: _headers),
      ),
    );
    final first = await read(uri);
    if (uri.queryParameters['no_paginate'] != '1') return first;
    // A list endpoint may still return pagination metadata when no_paginate
    // is requested. Follow page numbers on this same URI only, keeping the
    // selected branch, filters, sort, and authorization on every request.
    final all = <dynamic>[];
    final seen = <String>{};
    final branch = uri.queryParameters['branch_id'];
    var body = first;
    int? expectedPage, total, last;
    String? branchName;
    const incomplete = FormatException(
      'Жагсаалт дутуу ирлээ. Дахин ачаална уу.',
    );
    while (true) {
      final page = _ListPage(body, branch);
      branchName ??= page.branchName;
      if (page.branchName != null && branchName != page.branchName) {
        throw const FormatException('Жагсаалтын салбар зөрж байна.');
      }
      if (page.rows == null) {
        if (expectedPage == null) return first;
        throw incomplete;
      }
      final current = page.number ?? expectedPage ?? 1;
      if (expectedPage != null && current != expectedPage) throw incomplete;
      total ??= page.total;
      last ??= page.last;
      final rows = page.rows!;
      all.addAll(rows);
      final more =
          (last != null && current < last) ||
          (total != null && all.length < total) ||
          page.more;
      if (expectedPage != null || more) {
        if (rows.isEmpty || !seen.add(jsonEncode(rows))) throw incomplete;
      }
      if (!more) break;
      if (seen.length >= 10000 || (last != null && current >= last))
        throw incomplete;
      expectedPage = current + 1;
      body = await read(
        uri.replace(
          queryParameters: {
            ...uri.queryParameters,
            'page': expectedPage.toString(),
          },
        ),
      );
    }
    return {
      ...first,
      if (branchName != null) 'branch_name': branchName,
      'data': all,
      if (first['items'] is List) 'items': all,
      if (first['rows'] is List) 'rows': all,
      if (first['variants'] is List) 'variants': all,
    };
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> payload,
  ) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl$path'),
          headers: _headers,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 45));
    return _checked(response);
  }

  Future<String> companyNameByRegister(String registerNumber) async {
    final response = await timedHttp(
      'Байгууллага хайж байна',
      const Duration(seconds: 20),
      (client) => client.post(
        Uri.https('admin.oyudent.com', '/api/company/check-info'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'regNo': registerNumber.trim()}),
      ),
    );
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final result = body is Map ? body['result'] : null;
    final data = result is Map ? result['data'] : null;
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        data is! Map) {
      throw Exception(
        (body is Map ? body['message'] : null) ??
            (result is Map ? result['msg'] : null) ??
            'Байгууллагын мэдээллийг авч чадсангүй.',
      );
    }
    final name = data['name']?.toString().trim() ?? '';
    if (data['found'] == false || name.isEmpty) {
      throw const FormatException('Байгууллага олдсонгүй.');
    }
    return name;
  }

  Future<Map<String, dynamic>> orderDetails(String id, {String? branch}) async {
    final query = branch == null
        ? ''
        : '?branch_id=${Uri.encodeQueryComponent(branch)}';
    final response = await get(
      '/order/detail/${Uri.encodeComponent(id)}$query',
    );
    final data = response['data'];
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      throw const FormatException('Захиалгын мэдээлэл авах боломжгүй байна.');
    }
    return data;
  }

  Future<void> delete(String path) async {
    _checked(
      await http
          .delete(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 30)),
    );
  }

  Future<Map<String, dynamic>> uploadImage(
    String path, {
    required Map<String, String> fields,
    required PlatformFile image,
    String fieldName = 'image',
  }) async {
    if (token.isEmpty) throw Exception('Зураг оруулахын өмнө нэвтэрнэ үү.');
    if (image.bytes == null)
      throw Exception('${image.name} файлыг уншиж чадсангүй.');
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Accept'] = 'application/json'
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes(
          fieldName,
          image.bytes!,
          filename: image.name,
        ),
      );
    final streamed = await request.send().timeout(const Duration(seconds: 45));
    return _checked(
      http.Response(await streamed.stream.bytesToString(), streamed.statusCode),
    );
  }

  Map<String, dynamic> _checked(http.Response response) {
    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      body = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : {'data': decoded};
    } catch (_) {
      body = {'message': response.body};
    }
    final status = response.statusCode;
    if (status < 200 ||
        status >= 300 ||
        (body['status'] != null && body['status'] != 'success')) {
      final errors = body['errors'];
      final message = errors is List && errors.isNotEmpty
          ? errors.first.toString()
          : (body['message'] ??
                    body['error'] ??
                    'Системийн хүсэлт амжилтгүй ($status)')
                .toString();
      throw Exception(message);
    }
    return body;
  }
}

/// The admin service exposes both a flat data list and nested list responses.
class _ListPage {
  _ListPage(Map<String, dynamic> body, String? branch) {
    Object? value = body;
    while (value is Map) {
      final source = value;
      final meta = source['meta'];
      for (final section in [
        source,
        meta,
        source['pagination'],
        if (meta is Map) meta['pagination'],
      ]) {
        if (section is! Map) continue;
        if (branch != null) _checkBranch(section, branch);
        int? integer(Object? raw) => int.tryParse('$raw');
        number ??= integer(
          section['current_page'] ?? section['currentPage'] ?? section['page'],
        );
        last ??= integer(
          section['last_page'] ??
              section['lastPage'] ??
              section['total_pages'] ??
              section['totalPages'] ??
              section['page_count'],
        );
        total ??= integer(
          section['total_rows'] ??
              section['totalRows'] ??
              section['total_count'] ??
              section['totalCount'] ??
              section['total'],
        );
        final next =
            section['next_page'] ??
            section['nextPage'] ??
            section['next_page_url'];
        more |=
            section['has_more'] == true ||
            section['hasMore'] == true ||
            section['has_next'] == true ||
            (integer(next) ?? 0) > 0 ||
            (next is String && next.contains('page='));
      }
      value =
          source['items'] ??
          source['data'] ??
          source['rows'] ??
          source['list'] ??
          source['variants'];
    }
    if (value is List) rows = value;
  }

  void _checkBranch(Map section, String branch) {
    final nested = section['branch'];
    for (final entry in [section, if (nested is Map) nested]) {
      for (final key in [
        'branch_id',
        'branchId',
        'branchID',
        if (entry == nested) 'id',
      ]) {
        final value = entry[key]?.toString().trim() ?? '';
        if (value.isNotEmpty && value != branch) {
          throw const FormatException('Жагсаалтын салбар зөрж байна.');
        }
      }
    }
    // Keep the enclosing name for the caller's branch-reference check even
    // when the list is nested under data.items.
    final name =
        section['branch_name'] ??
        section['branchName'] ??
        (nested is Map ? nested['name'] ?? nested['branch_name'] : nested);
    if (name is String && name.trim().isNotEmpty) {
      branchName ??= name.trim();
      if (branchName != name.trim()) {
        throw const FormatException('Жагсаалтын салбар зөрж байна.');
      }
    }
  }

  String? branchName;
  List<dynamic>? rows;
  int? number, total, last;
  bool more = false;
}
