import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/main.dart';

class _Download extends FilePicker {
  String? csv;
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
  testWidgets(
    'Phone examples count, approve, trace, and keep changes out of the API',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> tap(String text) async {
        if (find.text(text).evaluate().isEmpty &&
            find.byTooltip('Цэс').evaluate().isNotEmpty) {
          await tester.tap(find.byTooltip('Цэс'));
          await tester.pumpAndSettle();
        }
        final target = find.text(text).last;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(home: LoginPage()),
          );
          await tester.pumpAndSettle();
          await tap('Агуулахын жишээ үзэх');
          await tap('Бага үлдэгдэл ≤ 5');
          expect(find.textContaining('L-A201'), findsNothing);
          expect(find.textContaining('L-A202'), findsOneWidget);
          await tap('Цэвэрлэх');
          await tester.enterText(find.byType(TextField), 'L-A201');
          await tester.pumpAndSettle();
          final download = _Download();
          FilePicker.platform = download;
          await tester.tap(find.byTooltip('CSV татах'));
          await tester.pumpAndSettle();
          expect(download.csv, contains('ЖИШЭЭ'));
          expect(download.csv, contains('L-A201'));
          expect(download.csv, isNot(contains('L-A202')));
          await tap('Уян композит A2');
          expect(find.text('12'), findsWidgets);
          await tap('Лот мөрдөх');
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'L-A201',
          );
          await tap('Лотоор хайх');
          expect(find.textContaining('EX-OUT-1'), findsOneWidget);
          await back();
          await tap('Тооллого');
          await tap('FLOW-A2 · L-A201 · A-02-03');
          await tester.enterText(find.byType(TextField).last, '10');
          await tap('Хяналтад илгээх');
          expect(find.textContaining('Зөрүү -2'), findsOneWidget);
          await tap('Жишээг батлах');
          await back();
          await tap('Барааны хөдөлгөөн');
          expect(find.textContaining('EX-CNT-1'), findsOneWidget);
          await back();
          await tap('Хугацааны хяналт');
          expect(find.textContaining('L-A201'), findsOneWidget);
          await tap('Хэтэрсэн');
          expect(find.textContaining('L-S301'), findsOneWidget);
          await back();
          await tap('Тавиурын байршил');
          await tester.tap(find.byTooltip('Тавиур оноох').first);
          await tester.pumpAndSettle();
          await tap('C-01-01');
          expect(find.textContaining('C-01-01 · L-A201'), findsOneWidget);
          await back();
          await tap('Нөхөн захиалга');
          expect(find.textContaining('13 ш захиалах'), findsOneWidget);
          await back();
          await tap('Цувралын мөрдөлт');
          await tap('L-A201 жишээг хайх');
          expect(find.textContaining('EX-OUT-1'), findsOneWidget);
          expect(find.textContaining('10 ш'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
        () => MockClient(
          (req) => throw StateError('Example made an API call: ${req.method}'),
        ),
      );
    },
  );

  testWidgets(
    'Live expiry and lot trace read branch stock and exact delivered lots',
    (tester) async {
      final expiry = DateTime.now()
          .add(const Duration(days: 10))
          .toIso8601String();
      final requests = <String>[];
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text).last);
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            const MaterialApp(
              home: WarehouseHome(token: 'fixture', userName: 'Worker'),
            ),
          );
          await tester.pumpAndSettle();
          await tap('Хяналт');
          await tap('Хугацааны хяналт');
          expect(find.textContaining('LOT-42'), findsOneWidget);
          expect(find.textContaining('L-A201'), findsNothing);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tap('Цувралын мөрдөлт');
          await tester.enterText(find.byType(TextField), 'lot-42');
          await tap('Лотоор хайх');
          expect(
            requests.where((s) => s.endsWith('/order/detail/9')),
            hasLength(1),
          );
          expect(find.textContaining('Clinic 1'), findsOneWidget);
          expect(find.textContaining('Other clinic'), findsNothing);
          expect(find.textContaining('Хайлт дутуу'), findsNothing);
        },
        () => MockClient((req) async {
          expect(req.method, 'GET');
          requests.add(req.url.path);
          Object data = [];
          if (req.url.path.endsWith('/branch/ref'))
            data = [
              {'id': 1, 'name': 'Main'},
            ];
          if (req.url.path.endsWith('/get-available-stocks'))
            data = [
              {
                'product_id': 2,
                'product_name': 'Real resin',
                'lot_no': 'LOT-42',
                'quantity': 5,
                'expiration_date': expiry,
              },
            ];
          if (req.url.path.endsWith('/order/list'))
            data = [
              {
                'id': 9,
                'status_code': 'ORDER_STATUS_DELIVERED',
                'branch_id': 1,
              },
            ];
          if (req.url.path.endsWith('/order/detail/9'))
            data = {
              'branch_id': 1,
              'company_name': 'Clinic 1',
              'items': [
                {'lot_no': 'LOT-42', 'quantity': 1},
              ],
            };
          return http.Response.bytes(
            utf8.encode(jsonEncode({'data': data})),
            200,
          );
        }),
      );
    },
  );
}
