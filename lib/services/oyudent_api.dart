import 'dart:async' show TimeoutException;
import 'dart:convert';
import 'dart:io' show IOException;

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

  /// Only read-only views should request a partial list. The caller
  /// must surface the warning and still check ownership of individual rows.
  Future<Map<String, dynamic>> get(
    String path, {
    String stage = 'Оюудентийн мэдээллийг ачаалж байна',
    Duration limit = const Duration(seconds: 30),
    bool allowPartial = false,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    Future<http.Response> read(Uri target) => timedHttp(
      stage,
      limit,
      (client) => client.get(target, headers: _headers),
    );
    final first = _checked(await read(uri));
    if (uri.queryParameters['no_paginate'] != '1') return first;

    // A no_paginate request may be capped. Retry an incomplete list once
    // from page 1 in normal mode, never concatenating the two attempts.
    final branch = uri.queryParameters['branch_id'];
    final query = {...uri.queryParametersAll};
    Future<Map<String, dynamic>?> readPage(int page) async {
      final target = uri.replace(queryParameters: {...query, 'page': '$page'});
      http.Response response;
      try {
        response = await read(target);
      } on TimeoutException {
        return null;
      } on http.ClientException {
        return null;
      } on IOException {
        return null;
      }
      final status = response.statusCode;
      if (status == 408 || status == 429 || status >= 500) return null;
      // Never degrade a permission failure into a partial response.
      return _checked(response);
    }

    Map<String, dynamic>? best;
    String? branchName;
    int? priorCount;
    Future<Map<String, dynamic>?> collect(
      Map<String, dynamic> start, {
      bool retry = false,
    }) async {
      final all = <dynamic>[];
      final seen = <String>{};
      int? total, last;
      bool scopedById = branch != null, scopedByName = branch != null;
      Map<String, dynamic> result({bool partial = false}) {
        final output = {...start};
        // Flattened rows can inherit an envelope only when every page
        // identifies the same branch, including nested data.items replies.
        if (branch != null) {
          for (final key in const [
            'branch',
            'branch_id',
            'branchId',
            'branchID',
            'branch_name',
            'branchName',
          ]) {
            output.remove(key);
          }
          if (scopedById) output['branch_id'] = branch;
          if ((scopedByName || scopedById) && branchName != null) {
            output['branch_name'] = branchName;
          }
        }
        // Some servers ignore branch_id on lists. Ignore explicit foreign
        // rows before returning a comparison prefix, while linked documents
        // (such as the sender embedded on a receipt) remain caller-checked.
        final visible = allowPartial && branch != null
            ? all.where((row) => !_foreignOwner(row, branch)).toList()
            : all;
        output['data'] = visible;
        for (final key in const [
          'items',
          'rows',
          'list',
          'variants',
          'records',
          'results',
        ]) {
          if (start[key] is List) output[key] = visible;
        }
        if (partial) output['partial'] = true;
        return output;
      }

      Map<String, dynamic>? incomplete() {
        if (!retry) priorCount = total;
        if (allowPartial && all.isNotEmpty) {
          final candidate = result(partial: true);
          if ((candidate['data'] as List).length >
              ((best?['data'] as List?)?.length ?? 0)) {
            best = candidate;
          }
        }
        return null;
      }

      var body = start;
      for (var current = 1; ; current++) {
        final page = _ListPage(body, branch);
        branchName ??= page.branchName;
        if (page.branchName != null && branchName != page.branchName) {
          throw const FormatException('Жагсаалтын салбар зөрж байна.');
        }
        final rows = page.rows;
        if (rows == null) {
          if (!retry &&
              current == 1 &&
              page.total == null &&
              page.last == null &&
              !page.more)
            return start;
          return incomplete();
        }
        // Some unpaged responses include a zeroed pager even with data.
        // A real page number mismatch or changed metadata remains an error.
        final unpaged =
            !retry &&
            current == 1 &&
            (page.number == 0 || page.number == null && page.last == 0);
        final count = unpaged && page.total == 0 && rows.isNotEmpty
            ? null
            : page.total;
        final end = page.last == 0 && current == 1 ? null : page.last;
        total ??= count ?? (retry && end == null ? priorCount : null);
        last ??= end;
        if ((!unpaged && page.number != null && page.number != current) ||
            (count != null && count != total) ||
            (end != null && end != last)) {
          return incomplete();
        }
        final size = all.length + rows.length;
        if (total != null && size > total && current > 1) return incomplete();
        final more =
            (last != null && current < last) ||
            (total != null && size < total) ||
            page.more;
        if ((current > 1 || more) &&
            (rows.isEmpty || !seen.add(jsonEncode(rows)))) {
          return incomplete();
        }
        scopedById &= page.hasBranchId;
        scopedByName &= page.branchName != null;
        all.addAll(rows);
        if (total != null && size > total) return incomplete();
        if (!more) {
          // A smaller or metadata-free restart cannot disprove missing rows.
          if (retry &&
              (size < (priorCount ?? 0) ||
                  current == 1 && total == null && last == null)) {
            return incomplete();
          }
          return result();
        }
        if (unpaged ||
            current >= 10000 ||
            (last != null && current >= last) ||
            total == size) {
          return incomplete();
        }
        final next = await readPage(current + 1);
        if (next == null) return incomplete();
        body = next;
      }
    }

    final result = await collect(first);
    if (result != null) return result;
    if (uri.path.endsWith('/list')) {
      query.remove('no_paginate');
      final restart = await readPage(1);
      if (restart != null) {
        final paged = await collect(restart, retry: true);
        if (paged != null) return paged;
      }
    }
    if (best != null) return best!;
    throw const FormatException('Жагсаалт дутуу ирлээ. Дахин ачаална уу.');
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
    if (data is Map<String, dynamic>) {
      final items = data['items'] ?? data['lines'] ?? data['products'];
      if (items is List) return {...data, 'items': items};
    }
    throw const FormatException('Захиалгын мэдээлэл авах боломжгүй байна.');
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

bool _foreignOwner(Object? row, String branch) {
  if (row is! Map) return false;
  final nested = row['branch'];
  return [
    row['branch_id'],
    row['branchId'],
    row['branchID'],
    if (nested is Map) ...[
      nested['id'],
      nested['branch_id'],
      nested['branchId'],
      nested['branchID'],
    ],
  ].any(
    (id) =>
        id != null &&
        id.toString().trim().isNotEmpty &&
        id.toString().trim() != branch,
  );
}

/// The admin service exposes both a flat data list and nested list responses.
class _ListPage {
  _ListPage(Map<String, dynamic> body, String? branch) {
    Object? value = body;
    while (value is Map) {
      final source = value;
      final meta = source['meta'];
      for (final (section, pagination) in [
        (source, false),
        (meta, false),
        (source['pagination'], true),
        (source['paginate'], true),
        (source['paginator'], true),
        (source['page_info'] ?? source['pageInfo'], true),
        if (meta is Map) (meta['pagination'], true),
      ]) {
        if (section is! Map) continue;
        if (branch != null) _checkBranch(section, branch);
        int? integer(Object? raw) => int.tryParse('$raw');
        final current = integer(
          section['current_page'] ??
              section['currentPage'] ??
              section['page_number'] ??
              section['pageNumber'] ??
              section['page'],
        );
        number ??= current;
        last ??= integer(
          section['last_page'] ??
              section['lastPage'] ??
              section['total_pages'] ??
              section['totalPages'] ??
              section['page_count'] ??
              section['pageCount'] ??
              (pagination ? section['pages'] : null),
        );
        // On invoices a bare "total" can be a monetary amount. Only a
        // pagination object or accompanying page size makes it a row count.
        final size = integer(
          section['per_page'] ??
              section['perPage'] ??
              section['page_size'] ??
              section['pageSize'] ??
              section['limit'] ??
              (pagination ? section['size'] : null),
        );
        total ??= integer(
          section['total_rows'] ??
              section['totalRows'] ??
              section['total_count'] ??
              section['totalCount'] ??
              section['total_items'] ??
              section['totalItems'] ??
              section['total_records'] ??
              section['totalRecords'] ??
              (pagination || (size ?? 0) > 0 ? section['total'] : null),
        );
        final next =
            section['next_page'] ??
            section['nextPage'] ??
            section['next_page_url'] ??
            section['nextPageUrl'];
        more |=
            const [
              'has_more',
              'hasMore',
              'has_next',
              'hasNext',
              'has_next_page',
              'hasNextPage',
            ].any((key) {
              final flag = section[key];
              return flag == true || flag == 1 || flag == '1' || flag == 'true';
            }) ||
            (integer(next) ?? 0) > (current ?? 0) ||
            (next is String && next.contains('page='));
      }
      value =
          source['items'] ??
          source['data'] ??
          source['rows'] ??
          source['list'] ??
          source['variants'] ??
          source['records'] ??
          source['results'];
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
        if (value.isEmpty) continue;
        hasBranchId = true;
        if (value != branch) {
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
  bool more = false, hasBranchId = false;
}
