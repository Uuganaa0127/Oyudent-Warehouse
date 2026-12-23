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
  const invoices =
      '/in-invoice/list?no_paginate=1&branch_id=C%26B&sort=-created_at,-id';

  test(
    'invoice amounts and unrelated totals do not trigger pagination',
    () async {
      for (final value in [
        {
          'total': 490000,
          'data': [1, 2],
        },
        {
          'meta': {'total': '490000'},
          'rows': [1, 2],
        },
        {
          'data': {
            'total': 490000,
            'items': [1, 2],
          },
        },
        {
          'total': 490000,
          'data': [1, 2],
          'pagination': {'total': 2},
        },
        {
          'total': 490000,
          'data': [1, 2],
          'current_page': 1,
          'last_page': 1,
        },
      ]) {
        var calls = 0;
        final body = await http.runWithClient(
          () => OyudentApi('test').get(invoices),
          () => MockClient((request) async {
            calls++;
            return _json(value);
          }),
        );
        expect(body['data'], [1, 2]);
        expect(calls, 1);
      }
    },
  );

  test(
    'keeps explicit row counts and page-size totals separate from money',
    () async {
      for (final metadata in [
        {'total_rows': '3'},
        {'totalCount': 3},
        {
          'pagination': {'total': 3},
        },
        {
          'meta': {'pageSize': 2, 'total': 3},
        },
      ]) {
        final calls = <String?>[];
        final body = await http.runWithClient(
          () => OyudentApi('test').get(invoices),
          () => MockClient((request) async {
            final page = request.url.queryParameters['page'];
            calls.add(page);
            final meta = metadata['meta'];
            return _json({
              'total': 490000,
              'data': page == '2' ? [3] : [1, 2],
              ...metadata,
              if (meta is Map) 'meta': {...meta, 'page': page ?? '1'},
            });
          }),
        );
        expect(body['data'], [1, 2, 3]);
        expect(calls, [null, '2']);
      }
    },
  );

  test(
    'restarts capped invoice lists once, preserving branch and filters',
    () async {
      final calls = <(String?, String?)>[];
      final body = await http.runWithClient(
        () => OyudentApi('test').get('$invoices&tag=a&tag=b'),
        () => MockClient((request) async {
          final url = request.url;
          expect(url.host, Uri.parse(OyudentApi.baseUrl).host);
          expect(url.path, endsWith('/in-invoice/list'));
          expect(request.headers['Authorization'], 'Bearer test');
          expect(url.queryParametersAll['tag'], ['a', 'b']);
          final query = url.queryParameters;
          expect(query['branch_id'], 'C&B');
          expect(query['sort'], '-created_at,-id');
          final page = query['page'];
          calls.add((query['no_paginate'], page));
          if (query.containsKey('no_paginate')) {
            return _json({
              'data': ['old'],
              'total_count': 3,
              'branch_name': 'Centech',
            });
          }
          return _json({
            'data': {
              'branch_id': 'C&B',
              'rows': page == '1' ? [1, 2] : [3],
              'pagination': {'page': page, 'pageCount': 2},
            },
          });
        }),
      );
      expect(calls, [('1', null), ('1', '2'), (null, '1'), (null, '2')]);
      expect(body['data'], [1, 2, 3]);
      expect(body['branch_name'], 'Centech');
    },
  );

  test('an incomplete retry never succeeds or loops', () async {
    for (final badPage in [
      {
        'data': [1],
      },
      {'data': <int>[]},
      {
        'data': [2],
        'current_page': 3,
      },
      {
        'data': [2],
        'total_count': 3,
      },
      {
        'data': [2, 3],
      },
      {
        'data': [2],
        'hasMore': true,
      },
      {'data': null},
    ]) {
      var calls = 0;
      await expectLater(
        http.runWithClient(
          () => OyudentApi('test').get(invoices),
          () => MockClient((request) async {
            expect(++calls, lessThanOrEqualTo(4));
            final query = request.url.queryParameters;
            if (query['page'] == '2') return _json(badPage);
            return _json({
              'total_count': 2,
              'data': [1],
            });
          }),
        ),
        throwsFormatException,
      );
      expect(calls, 4);
    }
  });

  test(
    'the retry cannot change branches or discard proof of missing pages',
    () async {
      for (final response in [
        {
          'data': [1],
        },
        {
          'data': [1],
          'branch_id': 'X',
          'last_page': 1,
        },
        {
          'data': [1],
          'branch_name': 'Oyudent',
          'last_page': 1,
        },
      ]) {
        var calls = 0;
        await expectLater(
          http.runWithClient(
            () => OyudentApi('test').get(invoices),
            () => MockClient((request) async {
              calls++;
              if (!request.url.queryParameters.containsKey('no_paginate'))
                return _json(response);
              return _json({
                'data': [1],
                'last_page': 2,
                'branch_name': 'Centech',
              });
            }),
          ),
          throwsFormatException,
        );
        expect(calls, 3);
      }
    },
  );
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

  const orders = '/order/list?no_paginate=1&branch_id=A&sort=-created_at,-id';
  test('zeroed unpaged order envelope preserves the verified branch', () async {
    var calls = 0;
    final body = await http.runWithClient(
      () => OyudentApi('test').get(orders),
      () => MockClient((request) async {
        calls++;
        return _json({
          'data': {
            'branch': {'id': 'A'},
            'items': [
              {'id': 'o1'},
              {'id': 'o2'},
            ],
            'pagination': {'page': 0, 'total_rows': 0, 'total_pages': 0},
          },
        });
      }),
    );
    expect(calls, 1);
    expect(body['branch_id'], 'A');
    expect(body['data'], hasLength(2));
    expect(body['partial'], isNull);
  });

  test('a zero-based unpaged hint retries via normal invoice paging', () async {
    final calls = <String?>[];
    final body = await http.runWithClient(
      () => OyudentApi('test').get(orders, allowPartial: true),
      () => MockClient((request) async {
        final query = request.url.queryParameters;
        final page = query['page'];
        calls.add(page);
        expect(query['branch_id'], 'A');
        expect(query['sort'], '-created_at,-id');
        if (page == null) {
          return _json({
            'data': ['original'],
            'pagination': {'page': 0, 'total_count': 3},
          });
        }
        expect(query.containsKey('no_paginate'), isFalse);
        return _json({
          'data': {
            'branchId': 'A',
            'records': page == '1' ? [1, 2] : [3],
            'paginator': {
              'pageNumber': page,
              'pages': '2',
              'size': 2,
              'total': 3,
            },
          },
        });
      }),
    );
    expect(calls, [null, '1', '2']);
    expect(body['data'], [1, 2, 3]);
    expect(body['branch_id'], 'A');
    expect(body['partial'], isNull);
  });

  test('transport failure retries before considering a partial list', () async {
    for (final partial in [true, false]) {
      final body = await http.runWithClient(
        () => OyudentApi('test').get(orders, allowPartial: partial),
        () => MockClient((request) async {
          final query = request.url.queryParameters;
          if (query['no_paginate'] == '1') {
            if (query['page'] == '2') throw http.ClientException('interrupted');
            return _json({
              'data': ['old'],
              'has_more': 1,
            });
          }
          final page = query['page'];
          return _json({
            'rows': page == '1' ? [1, 2] : [3],
            'meta': {'page': page, 'has_next': page == '1' ? 'true' : 'false'},
          });
        }),
      );
      expect(body['data'], [1, 2, 3]);
      expect(body['partial'], isNull);
    }
  });

  test('only comparison can retain the longest non-repeated prefix', () async {
    for (final longerRetry in [true, false]) {
      Future<Map<String, dynamic>> fetch(bool partial) => http.runWithClient(
        () => OyudentApi('test').get(orders, allowPartial: partial),
        () => MockClient((request) async {
          final q = request.url.queryParameters;
          final page = int.parse(q['page'] ?? '1');
          final retry = !q.containsKey('no_paginate');
          if (!retry)
            return _json({
              'data': longerRetry ? [10] : [10, 11, 12],
              'total_count': 4,
              'branch_id': 'A',
            });
          if (page == 3) return http.Response('', 503);
          return _json({
            'data': {
              'rows': [page],
              'branch_id': 'A',
              'total_count': 4,
            },
          });
        }),
      );
      await expectLater(fetch(false), throwsFormatException);
      final body = await fetch(true);
      expect(body['partial'], isTrue);
      expect(body['branch_id'], 'A');
      expect(body['data'], longerRetry ? [1, 2] : [10, 11, 12]);
    }
  });

  test(
    'branch conflicts and permission errors cannot be downgraded to partial',
    () async {
      for (final failure in [
        _json({
          'branch_id': 'B',
          'data': [2],
        }),
        http.Response('', 403),
      ]) {
        await expectLater(
          http.runWithClient(
            () => OyudentApi('test').get(orders, allowPartial: true),
            () => MockClient((r) async {
              if (r.url.queryParameters['page'] == '2') return failure;
              return _json({
                'branch_id': 'A',
                'data': [1],
                'total_count': 2,
              });
            }),
          ),
          throwsA(isA<Exception>()),
        );
      }
    },
  );

  test(
    'branch proof on page 1 cannot authorize anonymous later rows',
    () async {
      final result = await http.runWithClient(
        () => OyudentApi('test').get(orders, allowPartial: true),
        () => MockClient((r) async {
          final first = r.url.queryParameters['page'] == null;
          return _json({
            if (first) 'branch': {'id': 'A', 'name': 'Oyudent'},
            'data': [first ? 1 : 2],
            'total_count': 2,
          });
        }),
      );
      expect(result['data'], [1, 2]);
      expect(result['branch'], isNull);
      expect(result['branch_id'], isNull);
      expect(result['branch_name'], isNull);
    },
  );

  test(
    'a smaller restart cannot hide known gaps or admit foreign orders',
    () async {
      Future<Map<String, dynamic>> fetch(bool partial) => http.runWithClient(
        () => OyudentApi('test').get(orders, allowPartial: partial),
        () => MockClient((request) async {
          final unpaged = request.url.queryParameters.containsKey(
            'no_paginate',
          );
          return _json({
            'data': [
              if (unpaged) ...[
                {'branch_id': 'B', 'id': 'foreign'},
                {
                  'branch': {'id': 'B'},
                  'id': 'foreign2',
                },
              ],
              {'branchId': 'A', 'id': 'local'},
            ],
            'total_count': unpaged ? 4 : 1,
          });
        }),
      );
      await expectLater(fetch(false), throwsFormatException);
      final body = await fetch(true);
      expect(body['partial'], isTrue);
      expect(body['data'], [
        {'branchId': 'A', 'id': 'local'},
      ]);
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
