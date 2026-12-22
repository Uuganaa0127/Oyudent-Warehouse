import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/oyudent_api.dart';
import 'package:oyudent_warehouse/services/box_recognition.dart';

class _Picker extends FilePicker {
  String? csv;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    return FilePickerResult([
      for (int i = 0; i < 2; i++)
        PlatformFile(name: 'box-$i.png', size: bytes.length, bytes: bytes),
    ]);
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    csv = utf8.decode(bytes!);
    return null;
  }
}

void main() {
  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'Missing product request at $width, pictures required, optional lot',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 750);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        FilePicker.platform = _Picker();
        Future<void> tap(String text) async {
          final f = find.text(text).last;
          await t.ensureVisible(f);
          await t.tap(f);
          await t.pumpAndSettle();
        }

        await http.runWithClient(
          () async {
            await t.pumpWidget(
              const MaterialApp(
                home: WarehouseHome(token: 'token', userName: 'user'),
              ),
            );
            await t.pumpAndSettle();

            await t.enterText(find.byType(TextField), 'BOX-000');
            await t.pumpAndSettle();
            if (width > 400) {
              await tap('Тоолох');
              expect(find.text('Бараа олдсонгүй.'), findsOneWidget);
            }
            await tap('Барааны хүсэлт');
            expect(find.text('BOX-000'), findsOneWidget);
            expect(
              t
                  .widget<OutlinedButton>(
                    find.widgetWithText(
                      OutlinedButton,
                      'Хүсэлтийг зургаар татах',
                    ),
                  )
                  .onPressed,
              isNull,
            );
            await tap('Зураг сонгох');
            expect(find.text('Хайрцгийн зураг (2/4)'), findsOneWidget);
            await t.tap(find.byTooltip('Зураг хасах').first);
            await t.pumpAndSettle();
            expect(find.text('Хайрцгийн зураг (1/4)'), findsOneWidget);
            if (width > 400)
              await t.enterText(find.byType(TextField).last, 'LOT-22');
            expect(
              t
                  .widget<OutlinedButton>(
                    find.widgetWithText(
                      OutlinedButton,
                      'Хүсэлтийг зургаар татах',
                    ),
                  )
                  .onPressed,
              isNotNull,
            );
            expect(t.takeException(), isNull);
          },
          () => MockClient(
            (req) async => http.Response(
              jsonEncode({
                'data': req.url.path.endsWith('/branch/ref')
                    ? [
                        {'id': 1, 'name': 'Oyudent'},
                      ]
                    : [],
              }),
              200,
            ),
          ),
        );
      },
    );
  }
  testWidgets(
    'Quick branch count accepts zero, exports once, and never writes stock',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 740);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      List<dynamic> submitted = [];
      final picker = _Picker();
      FilePicker.platform = picker;
      Future<void> tap(String text) async {
        await t.tap(find.text(text).last);
        await t.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await t.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'test', userName: 'Tester'),
            ),
          );
          await t.pumpAndSettle();
          await tap('Тоолох');
          expect(find.text('0 / 1 тоолсон'), findsOneWidget);
          expect(find.textContaining('Нэхэмжлэх № CT-001'), findsOneWidget);
          expect(
            find.textContaining('Дуусах огноо · 2027-02-28'),
            findsOneWidget,
          );
          await t.enterText(find.byType(TextField), '8901');
          await t.pumpAndSettle();
          await t.testTextInput.receiveAction(TextInputAction.search);
          await t.pumpAndSettle();
          await tap('Хадгалаад үргэлжлүүлэх');
          expect(find.textContaining('эерэг бүхэл'), findsOneWidget);
          await t.tap(find.byTooltip('Нэгээр нэмэх'));
          await t.tap(find.byTooltip('Нэгээр хасах'));
          await t.pumpAndSettle();
          final dateField = find.widgetWithText(TextField, 'Дуусах огноо');
          expect(t.widget<TextField>(dateField).controller!.text, '2027-02-28');
          await t.tap(find.byTooltip('Дуусах огноо сонгох'));
          await t.pumpAndSettle();
          expect(find.byType(DatePickerDialog), findsOneWidget);
          await tap('Cancel');
          await t.enterText(dateField, '2027-02-29');
          await t.pumpAndSettle();
          expect(
            t.widget<TextField>(dateField).decoration!.errorText,
            isNotNull,
          );
          await tap('Хадгалаад үргэлжлүүлэх');
          expect(dateField, findsOneWidget);
          await t.enterText(dateField, '2028-2-29');
          await t.pumpAndSettle();
          await tap('Хадгалаад үргэлжлүүлэх');
          expect(find.text('1 / 1 тоолсон'), findsOneWidget);
          expect(
            find.textContaining('Дуусах огноо · 2028-02-29'),
            findsOneWidget,
          );
          await t.pageBack();
          await t.pumpAndSettle();
          await tap('Тоолох');
          await tap('Зөрүү хянах');
          expect(find.textContaining('Тоолсон 0 · Зөрүү -7'), findsOneWidget);
          expect(
            find.textContaining('Системийн огноо · 2027-02-28'),
            findsOneWidget,
          );
          await tap('Засах');
          expect(t.widget<TextField>(dateField).controller!.text, '2028-02-29');
          await tap('Хадгалаад зөрүү харах');
          await tap('Тооллого CSV татах');
          expect(picker.csv, contains('LOT-7'));
          expect(picker.csv, contains('CT-001'));
          expect(picker.csv, contains('"2027-02-28","2028-02-29"'));
          expect(picker.csv, contains('Tester'));
          {
            await tap('Батлуулахаар илгээх');
            expect(submitted.single['stock_id'], 'lot-7');
            expect(submitted.single['counted'], 0);
            expect(submitted.single['expected'], 7);
            expect(submitted.single['expiration_date'], '2028-02-29');
            await t.tap(find.byTooltip('Миний тооллогууд'));
            await t.pumpAndSettle();
            await tap('Centech · #4');
            expect(find.textContaining('Тоолсон 0 · Зөрүү -7'), findsOneWidget);
            expect(
              find.textContaining('Дуусах огноо · 2028-02-29'),
              findsOneWidget,
            );
          }
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          final path = req.url.path;
          if (path.endsWith('/warehouse/counts')) {
            expect(req.url.queryParameters['branch_id'], '2');
            expect(req.headers['Authorization'], 'Bearer test');
            if (req.method == 'POST') {
              submitted = jsonDecode(utf8.decode(req.bodyBytes));
              return http.Response('{"data":{"id":4}}', 200);
            }
            final details = req.url.queryParameters['id'] == '4';
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'data': details
                      ? submitted
                      : [
                          {'id': 4, 'saved': '2026-12-18T06:00:00Z', 'n': 1},
                        ],
                }),
              ),
              200,
            );
          }
          expect(req.method, 'GET');
          final rows = path.endsWith('/branch/ref')
              ? [
                  {'id': 2, 'name': 'Centech'},
                ]
              : path.endsWith('/get-available-stocks')
              ? [
                  {
                    'product_id': 9,
                    'id': 'lot-7',
                    'product_name': 'Resin',
                    'barcode': '8901',
                    'quantity': 7,
                    'lot_no': 'LOT-7',
                    'invoice_number': 'CT-001',
                    'expiration_date': '2027-02-28T00:00:00Z',
                    'warehouse_name': 'Shelf A',
                  },
                  {
                    'id': 'virtual',
                    'product_id': 10,
                    'in_invoice_id': '00000000-0000-0000-0000-000000000000',
                    'quantity': 0,
                    'product_name': 'Placeholder',
                  },
                ]
              : [];
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': rows})),
            200,
          );
        }),
      );
    },
  );
  testWidgets('Count review rejects other branches in both headers and lines', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 860);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await http.runWithClient(
      () async {
        await t.pumpWidget(
          const MaterialApp(
            home: WarehouseHome(
              token: 'test',
              userName: 'Reviewer',
              countAccess: CountAccess.decide,
            ),
          ),
        );
        await t.pumpAndSettle();
        await tap('Тооллого хянах');
        expect(find.textContaining('Wrong branch'), findsNothing);
        expect(find.textContaining('Unknown branch'), findsNothing);
        await tap('#1 · Centech · 1 мөр');
        expect(find.textContaining('Дуусах огноо · 2030-03'), findsOneWidget);
        expect(find.text('Батлах'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        await tap('#2 · Centech · 1 мөр');
        expect(
          find.textContaining('Тайлангийн салбар эсвэл дугаар зөрж байна.'),
          findsOneWidget,
        );
        expect(find.text('Батлах'), findsNothing);
        expect(find.text('Буцаах'), findsNothing);
        expect(t.takeException(), isNull);
      },
      () => MockClient((req) async {
        expect(req.method, 'GET');
        final rows = <Map<String, dynamic>>[];
        if (req.url.path.endsWith('/branch/ref')) {
          rows.addAll([
            {'id': 2, 'name': 'Centech'},
            {'id': 1, 'name': 'Oyudent'},
          ]);
        }
        if (req.url.path.endsWith('/warehouse/counts/review')) {
          expect(req.url.queryParameters['branch_id'], '2');
          final id = req.url.queryParameters['id'];
          if (id == null) {
            const header = {
              'n': 1,
              'status': 'pending',
              'branch': 'Centech',
              'author': 'Right branch',
            };
            rows.addAll([
              {...header, 'id': 1, 'branch_id': 2},
              {...header, 'id': 2},
              {...header, 'id': 3, 'branch_id': 1, 'author': 'Wrong branch ID'},
              {
                ...header,
                'id': 4,
                'branch': 'Oyudent',
                'author': 'Wrong branch name',
              },
              {...header, 'id': 5, 'branch': null, 'author': 'Unknown branch'},
              {
                ...header,
                'id': 6,
                'branch_id': 2,
                'branch': 'Oyudent',
                'author': 'Wrong branch label',
              },
            ]);
          } else {
            rows.add({
              'branch_id': id == '1' ? 2 : 1,
              'product': 'Resin',
              'expiration_date': '2030-03',
              'expected': 3,
              'counted': 4,
              'delta': 1,
              'balance': 3,
            });
          }
        }
        return http.Response(jsonEncode({'data': rows}), 200);
      }),
    );
  });
  for (final scenario in [
    if (!OyudentApi.inboxEnabled) 'counter',
    'photo',
    'message',
  ]) {
    testWidgets(
      'Box request $scenario fills a draft without warehouse writes',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(scenario == 'photo' ? 1280 : 360, 800);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        FilePicker.platform = _Picker();
        Future<void> tap(String label) async {
          final target = find.text(label).last;
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
        }

        final requests = <http.Request>[];
        final writes = <String>[];
        const fields = {
          BoxField.name: 'Dental Flow',
          BoxField.reference: 'REF-022',
          BoxField.manufacturer: 'DENTAL CO',
          BoxField.barcode: '001200',
          BoxField.color: 'A2',
          BoxField.weight: '2 g',
          BoxField.category: 'Composite',
          BoxField.lot: '0003',
          BoxField.expiry: '2028-09',
        };
        await http.runWithClient(
          () async {
            await t.pumpWidget(
              const MaterialApp(
                home: WarehouseHome(
                  token: 'warehouse-token',
                  userName: 'StaffName',
                ),
              ),
            );
            await t.pumpAndSettle();
            if (scenario == 'counter') {
              await t.enterText(find.byType(TextField), 'Not-Found-Ref');
              await t.pumpAndSettle();
              await tap('Барааны хүсэлт');
              await t.enterText(
                find.widgetWithText(TextField, 'Лотын дугаар (заавал биш)'),
                'LOT-MANUAL',
              );
              await t.pumpAndSettle();
            } else {
              await tap('Бараа');
              await tap('Бараа нэмэх');
              await tap('Хүсэлтээс бөглөх');
            }
            if (scenario == 'message') {
              await t.enterText(
                find.widgetWithText(
                  TextField,
                  'Хүсэлтийн текстийг энд хуулна уу',
                ),
                'Бараа бүртгүүлэх хүсэлт\n${boxSummary(fields)}',
              );
              await t.pumpAndSettle();
              await tap('Текстээс бөглөх');
              expect(requests, isEmpty);
            } else {
              await tap('Зураг сонгох');
              expect(requests, isEmpty);
              await t.enterText(
                find.widgetWithText(TextField, 'Kimi API түлхүүр'),
                'box-key',
              );
              await tap('AI-аар бөглөх');
              final req = requests.single;
              expect(req.headers['Authorization'], 'Bearer box-key');
              expect(req.body, isNot(contains('warehouse-token')));
              expect(req.body, isNot(contains('StaffName')));
              expect(req.body, isNot(contains('LOT-MANUAL')));
              final photos = jsonDecode(req.body)['messages'].last['content'];
              expect(photos, hasLength(2));
              expect(
                photos.first['image_url']['url'],
                startsWith('data:image/png;base64,'),
              );
            }
            expect(find.text('Dental Flow'), findsOneWidget);
            expect(find.text('001200'), findsOneWidget);
            expect(find.textContaining('Давхардлыг шалгана'), findsOneWidget);
            expect(find.text('2028-09'), findsOneWidget);
            if (scenario == 'counter') {
              expect(find.text('LOT-MANUAL'), findsOneWidget);
              await t.enterText(
                find.widgetWithText(TextField, 'Барааны нэр'),
                'Corrected',
              );
              await tap('AI-аар бөглөх');
              expect(find.text('Corrected'), findsOneWidget);
              final remove = find.byTooltip('Зураг хасах').first;
              await t.ensureVisible(remove);
              await t.tap(remove);
              await t.pumpAndSettle();
              expect(find.text('001200'), findsNothing);
              expect(find.text('Corrected'), findsOneWidget);
              expect(find.text('LOT-MANUAL'), findsOneWidget);
            } else {
              await tap('Бүртгэлийн маягтад оруулах');
              expect(
                find.widgetWithText(TextField, 'Dental Flow'),
                findsOneWidget,
              );
              expect(find.widgetWithText(TextField, 'REF-022'), findsOneWidget);
              expect(find.widgetWithText(TextField, '001200'), findsOneWidget);
              expect(
                find.widgetWithText(TextField, 'Dental Co'),
                findsOneWidget,
              );
              expect(find.widgetWithText(TextField, '2 g'), findsOneWidget);
              expect(
                find.widgetWithText(TextField, 'Composite'),
                findsOneWidget,
              );
              expect(find.widgetWithText(TextField, 'A2'), findsOneWidget);
              expect(find.widgetWithText(TextField, '0003'), findsNothing);
              expect(find.text('Хүсэлтийн мэдээлэл'), findsOneWidget);
            }
            expect(writes, isEmpty);
            expect(t.takeException(), isNull);
          },
          () => MockClient((req) async {
            if (req.url.host == 'api.moonshot.ai') {
              requests.add(req);
              return http.Response(
                jsonEncode({
                  'choices': [
                    {
                      'message': {
                        'content': jsonEncode({
                          for (final f in fields.entries) f.key.name: f.value,
                          'quantity': 200,
                          'price': 20000,
                        }),
                      },
                    },
                  ],
                }),
                200,
              );
            }
            if (req.method != 'GET') writes.add(req.url.path);
            final path = req.url.path;
            final rows = path.endsWith('/branch/ref')
                ? [
                    {'id': 1, 'name': 'Oyudent'},
                  ]
                : path.endsWith('/get-available-stocks')
                ? [
                    {
                      'product_id': 9,
                      'product_name': 'Existing',
                      'barcode': '001200',
                      'quantity': 1,
                    },
                  ]
                : path.endsWith('/partner/list')
                ? [
                    {'code': 'd', 'name': 'Dental Co'},
                  ]
                : path.endsWith('PRODUCT_CATEGORY')
                ? [
                    {'code': 'c', 'name': 'Composite'},
                  ]
                : path.endsWith('PRODUCT_COLOR')
                ? [
                    {'code': 'a', 'name': 'A2'},
                  ]
                : [];
            return http.Response(jsonEncode({'data': rows}), 200);
          }),
        );
      },
    );
  }
  if (OyudentApi.inboxEnabled) {
    testWidgets(
      'Counter sends the box once, admin receives a prefilled registration and confirms it',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(360, 800);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        FilePicker.platform = _Picker();
        Future<void> tap(String label) async {
          final target = find.text(label).last;
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
        }

        Future<void> signIn(String name) async {
          await t.pumpWidget(
            MaterialApp(
              key: ValueKey(name),
              home: WarehouseHome(token: name, userName: name),
            ),
          );
          await t.pumpAndSettle();
        }

        Map<String, dynamic>? submitted;
        var available = false;
        final writes = <String>[];
        await http.runWithClient(
          () async {
            await signIn('counter');
            expect(find.byTooltip('Барааны хүсэлтүүд'), findsNothing);
            await t.enterText(find.byType(TextField), 'New-box');
            await t.pumpAndSettle();
            await tap('Барааны хүсэлт');
            await tap('Зураг сонгох');
            expect(find.text('Kimi API түлхүүр'), findsNothing);
            await t.enterText(
              find.widgetWithText(TextField, 'Лотын дугаар (заавал биш)'),
              'L-002',
            );
            await t.enterText(
              find.widgetWithText(TextField, 'Дуусах огноо'),
              '2028-8',
            );
            await t.pumpAndSettle();
            await tap('Админд илгээх');
            expect(find.text('Админд илгээсэн · #13'), findsOneWidget);
            expect(submitted!['branch'], '1');
            expect(submitted!['photos'], hasLength(2));
            expect(submitted!['fields'], {'lot': 'L-002', 'expiry': '2028-08'});
            expect(submitted!['nonce'], hasLength(32));
            await signIn('admin');
            expect(find.byTooltip('Барааны хүсэлтүүд'), findsOneWidget);
            available = true;
            await t.pump(const Duration(seconds: 16));
            await t.pumpAndSettle();
            expect(find.textContaining('шинэ хүсэлт ирлээ'), findsOneWidget);
            await tap('Нээх');
            expect(find.textContaining('Маягт бэлэн'), findsOneWidget);
            await tap('Dental Flow');
            expect(
              find.widgetWithText(TextField, 'Dental Flow'),
              findsOneWidget,
            );
            expect(find.widgetWithText(TextField, '001200'), findsOneWidget);
            expect(find.widgetWithText(TextField, 'Dental Co'), findsOneWidget);
            expect(find.widgetWithText(TextField, 'Composite'), findsOneWidget);
            expect(find.byType(Image), findsAtLeastNWidgets(2));
            expect(writes, ['submit']);
            await tap('Бараа хадгалах');
            expect(writes, [
              'submit',
              'claim',
              'product',
              'variant',
              'complete',
            ]);
            expect(t.takeException(), isNull);
          },
          () => MockClient((req) async {
            http.Response reply(Object data) => http.Response.bytes(
              utf8.encode(jsonEncode({'data': data})),
              200,
            );
            final path = req.url.path;
            if (path.endsWith('/warehouse-api/box-requests')) {
              if (req.method == 'POST') {
                final payload = jsonDecode(utf8.decode(req.bodyBytes));
                final action = payload['action'];
                writes.add(action);
                if (action == 'submit') submitted = payload;
                if (action == 'complete') available = false;
                return reply({'id': 13});
              }
              if (req.headers['Authorization'] == 'Bearer counter')
                return reply({'admin': false});
              final row = {
                'id': 13,
                'state': 'ready',
                'worker': 'counter',
                'branch': '1',
                'code': 'New-box',
                'shelf': 'A1',
                'fields': {
                  'name': 'Dental Flow',
                  'manufacturer': 'Dental Co',
                  'category': 'Composite',
                  'barcode': '001200',
                  'lot': 'L-002',
                },
              };
              if (req.url.queryParameters['id'] == '13')
                return reply({...row, 'photos': submitted!['photos']});
              return reply({
                'admin': true,
                'configured': true,
                'requests': [if (available) row],
              });
            }
            if (req.method == 'POST') {
              writes.add(
                path.endsWith('/product/')
                    ? 'product'
                    : path.endsWith('/product/variant/')
                    ? 'variant'
                    : path,
              );
              return reply({'id': '99'});
            }
            if (path.endsWith('/branch/ref'))
              return reply([
                {'name': 'Oyudent', 'id': 1},
              ]);
            if (path.endsWith('/partner/list'))
              return reply([
                {'code': 'd', 'name': 'Dental Co'},
              ]);
            if (path.endsWith('PRODUCT_CATEGORY'))
              return reply([
                {'code': 'c', 'name': 'Composite'},
              ]);
            return reply([]);
          }),
        );
      },
    );
  }
}
