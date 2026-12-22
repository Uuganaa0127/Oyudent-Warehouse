import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/services/oyudent_api.dart';

http.Response _json(Object value) =>
    http.Response.bytes(utf8.encode(jsonEncode(value)), 200);

void main() {
  const stockPath =
      '/order/get-available-stocks?no_paginate=1&branch_id=A%20B&sort=-id';
  test('preserves nested branch names for branch-reference checks', () async {
    final body = await http.runWithClient(
      () => OyudentApi('test').get(stockPath),
      () => MockClient(
        (request) async => _json({
          'data': {
            'branch': {'id': 'A B', 'name': 'Oyudent'},
            'items': [1],
          },
        }),
      ),
    );
    expect(body['branch_name'], 'Oyudent');
    expect(body['data'], [1]);
  });

  test('rejects nested branch conflicts in pagination metadata', () async {
    await expectLater(
      http.runWithClient(
        () => OyudentApi('test').get(stockPath),
        () => MockClient(
          (request) async => _json({
            'data': [1],
            'meta': {
              'branch': {'id': 'B'},
            },
          }),
        ),
      ),
      throwsFormatException,
    );
  });

  test(
    'collects all lots past 16 and keeps filters and host on every page',
    () async {
      final pages = <String?>[];
      final body = await http.runWithClient(
        () => OyudentApi('test').get(stockPath),
        () => MockClient((request) async {
          final uri = request.url;
          final query = uri.queryParameters;
          expect(uri.host, Uri.parse(OyudentApi.baseUrl).host);
          expect(uri.path, endsWith('/order/get-available-stocks'));
          expect(query['branch_id'], 'A B');
          expect(query['sort'], '-id');
          expect(request.headers['Authorization'], 'Bearer test');
          pages.add(query['page']);
          final second = query['page'] == '2';
          return _json({
            'data': {
              'items': [
                for (int i = second ? 16 : 0; i < (second ? 18 : 16); i++)
                  {'id': i, 'quantity': i, 'product_id': 1},
              ],
              'pagination': {
                'current_page': second ? 2 : 1,
                'last_page': 2,
                'total': 18,
                if (!second) 'next_page_url': 'https://other.invalid/?page=2',
              },
            },
          });
        }),
      );
      expect(pages, [null, '2']);
      expect(
        (body['data'] as List).map((row) => row['id']),
        List.generate(18, (i) => i),
      );
    },
  );

  test(
    'reports repeated or missing pages instead of double counting a lot',
    () async {
      for (final extra in [
        <int>[1],
        <int>[],
      ]) {
        var calls = 0;
        await expectLater(
          http.runWithClient(
            () => OyudentApi('test').get(stockPath),
            () => MockClient(
              (request) async => _json({
                'data': ++calls == 1 ? [1] : extra,
                'total_count': 2,
              }),
            ),
          ),
          throwsFormatException,
        );
        expect(calls, 2);
      }
    },
  );

  test(
    'rejects a different branch even inside the second page envelope',
    () async {
      await expectLater(
        http.runWithClient(
          () => OyudentApi('test').get(stockPath),
          () => MockClient((request) async {
            final first = !request.url.queryParameters.containsKey('page');
            return _json({
              'data': {
                'branchId': first ? 'A B' : 'B',
                'rows': [first ? 1 : 2],
              },
              'meta': {'hasMore': first},
            });
          }),
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'keeps detail objects and deliberately paginated lists unchanged',
    () async {
      final payload = {
        'data': {
          'items': [1],
          'page': 1,
          'total': 5,
        },
      };
      final body = await http.runWithClient(
        () => OyudentApi('test').get('/order/list?branch_id=A&page=1'),
        () => MockClient((request) async => _json(payload)),
      );
      expect(body, payload);
    },
  );
}
