import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

class _CountPicker extends FilePicker {
  String csv = '';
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
  for (final width in [360.0, 768.0, 1280.0]) {
    testWidgets(
      'Open a product, find a specific variant and export its identifiers at $width',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 860);
        addTearDown(t.view.reset);
        final picker = _CountPicker();
        FilePicker.platform = picker;
        Future<void> tap(Finder f) async {
          await t.tap(f);
          await t.pumpAndSettle();
        }

        Future<void> search(String term) async {
          await t.enterText(find.byType(TextField), term);
          await t.pumpAndSettle();
        }

        await http.runWithClient(
          () async {
            await t.pumpWidget(
              const MaterialApp(
                home: WarehouseHome(token: 't', userName: 'Staff'),
              ),
            );
            await t.pumpAndSettle();
            await tap(find.text('Тоолох').last);
            final group = find.text('Resin Kit');
            final red = find.textContaining('Хувилбар · Red');
            final blue = find.textContaining('Хувилбар · Blue');
            expect(group, findsOneWidget);
            expect(find.textContaining('2 хувилбар · 3 мөр'), findsOneWidget);
            expect(
              find.textContaining('Код KIT-6 · REF R-40 · SKU BND-7'),
              findsOneWidget,
            );
            expect(red, findsNothing);
            expect(blue, findsNothing);
            await tap(group);
            expect(red, findsNWidgets(2));
            expect(blue, findsOneWidget);
            expect(find.text('Нэхэмжлэх № CT-1'), findsOneWidget);
            expect(find.text('Нэхэмжлэх № CT-3'), findsOneWidget);
            await tap(group);
            expect(red, findsNothing);
            for (final term in ['kit-6', 'r40', 'bnd-7', 'Resin']) {
              await search(term);
              expect(group, findsOneWidget);
              expect(red, findsNWidgets(2));
              expect(blue, findsOneWidget);
            }
            for (final term in [
              'Resin blue',
              'KIT6 SM',
              'B204',
              'VN-B',
              'BL-22',
              'azure',
            ]) {
              await search(term);
              expect(group, findsOneWidget);
              expect(red, findsNothing);
              expect(blue, findsOneWidget);
              expect(
                find.textContaining('Код VN-B · REF B-204 · SKU BL-22'),
                findsOneWidget,
              );
              expect(find.text('Нэхэмжлэх № CT-2'), findsOneWidget);
            }
            for (final term in ['R-40 foreign', 'red b204']) {
              await search(term);
              expect(find.text('Бараа олдсонгүй.'), findsOneWidget);
            }
            await search('lot-d');
            expect(red, findsOneWidget);
            expect(blue, findsNothing);
            expect(find.text('Нэхэмжлэх № CT-3'), findsOneWidget);
            await search('b204');
            await tap(blue);
            await t.enterText(
              find.widgetWithText(TextField, 'Тоолсон тоо'),
              '8',
            );
            await tap(find.text('Хадгалаад зөрүү харах'));
            await tap(find.text('Тооллого CSV татах'));
            final csv = const LineSplitter().convert(picker.csv);
            expect(csv, hasLength(2));
            expect(
              csv.first,
              contains('"REF","Код","Барааны REF","Барааны SKU","Барааны код"'),
            );
            expect(csv.last, contains('"BL-22","8822"'));
            expect(csv.last, endsWith('"B-204","VN-B","R-40","BND-7","KIT-6"'));
            expect(csv.last, contains('CT-2'));
            await tap(find.text('Тоолох'));
            expect(find.text('1 / 3 тоолсон'), findsOneWidget);
            expect(find.text('1 / 3'), findsOneWidget);
            expect(t.takeException(), isNull);
          },
          () => MockClient((req) async {
            expect(req.method, 'GET');
            final path = req.url.path;
            http.Response data(Object d) =>
                http.Response.bytes(utf8.encode(jsonEncode({'data': d})), 200);
            if (path.endsWith('/branch/ref'))
              return data([
                {'id': 'A', 'name': 'Centech'},
                {'id': 'B', 'name': 'Oyudent'},
              ]);
            if (path.endsWith('/product/list'))
              return data([
                {
                  'id': 7,
                  'name': 'Resin Kit',
                  'refNumber': 'R-40',
                  'sku': 'BND-7',
                  'code': 'KIT-6',
                  'variants': [
                    {
                      'id': 1,
                      'name': 'Red',
                      'ref': 'R-202',
                      'sku': 'RD-20',
                      'code': 'VN-R',
                      'barCode': '8821',
                    },
                    {
                      'id': 2,
                      'name': 'Blue',
                      'ref_number': 'B-204',
                      'sku': 'BL-22',
                      'variantCode': 'VN-B',
                      'barCode': '8822',
                      'sizeName': 'SM',
                      'colorName': 'Navy',
                      'colorCode': 'AZURE',
                    },
                    {'id': 3, 'name': 'Foreign', 'branch_id': 'B'},
                  ],
                },
              ]);
            if (path.endsWith('/get-available-stocks'))
              return data([
                for (int i = 1; i <= 3; i++)
                  {
                    'branch_id': 'A',
                    'product_id': 7,
                    'stock_id': 's$i',
                    'variant_id': i == 2 ? 2 : 1,
                    'product_name': 'Resin Kit',
                    'quantity': 8,
                    'invoice_number': 'CT-$i',
                    'lot_no': i == 3 ? 'LOT-D' : 'LOT-$i',
                    'expiration_date': '2030-09-01',
                  },
              ]);
            if (path.endsWith('/warehouse/locations'))
              return data({'warehouses': [], 'locations': [], 'rows': []});
            return data([]);
          }),
        );
      },
    );
  }
}
