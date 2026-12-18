import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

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
          await t.enterText(find.byType(TextField), '8901');
          await t.pumpAndSettle();
          await t.testTextInput.receiveAction(TextInputAction.search);
          await t.pumpAndSettle();
          await tap('Хадгалаад үргэлжлүүлэх');
          expect(find.textContaining('эерэг бүхэл'), findsOneWidget);
          await t.tap(find.byTooltip('Нэгээр нэмэх'));
          await t.tap(find.byTooltip('Нэгээр хасах'));
          await t.pumpAndSettle();
          await tap('Хадгалаад үргэлжлүүлэх');
          expect(find.text('1 / 1 тоолсон'), findsOneWidget);
          await tap('Зөрүү хянах');
          expect(find.textContaining('Тоолсон 0 · Зөрүү -7'), findsOneWidget);
          await tap('Тооллого CSV татах');
          expect(picker.csv, contains('LOT-7'));
          expect(picker.csv, contains('Tester'));
          if (const bool.fromEnvironment('WAREHOUSE_SERVER')) {
            await tap('Тайлан хадгалах');
            expect(submitted.single['counted'], 0);
            expect(submitted.single['expected'], 7);
            await t.tap(find.byTooltip('Миний тооллогууд'));
            await t.pumpAndSettle();
            await tap('Centech · #4');
            expect(find.textContaining('Тоолсон 0 · Зөрүү -7'), findsOneWidget);
          }
          expect(t.takeException(), isNull);
        },
        () => MockClient((req) async {
          final path = req.url.path;
          if (path.endsWith('/warehouse-api/counts')) {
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
                    'product_name': 'Resin',
                    'barcode': '8901',
                    'quantity': 7,
                    'lot_no': 'LOT-7',
                    'warehouse_name': 'Shelf A',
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
}
