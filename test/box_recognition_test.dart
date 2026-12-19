import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/services/box_recognition.dart';

void main() {
  final jpeg = Uint8List.fromList([255, 216, 255, 0]);
  Future<BoxValues> read(Map<String, dynamic> data, {int status = 200}) =>
      http.runWithClient(
        () => readBoxPhotos('test-key', [jpeg]),
        () => MockClient((req) async {
          expect(
            req.url.toString(),
            'https://api.moonshot.ai/v1/chat/completions',
          );
          expect(req.body, contains('data:image/jpeg;base64,'));
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': jsonEncode(data)},
                  },
                ],
              }),
            ),
            status,
          );
        }),
      );

  test(
    'Product fields survive sharing and untrusted fields are ignored',
    () async {
      final result = await read({
        'name': 'Шүдний материал',
        'barcode': '00001',
        'reference': 'A-1',
        'lot': 'unknown',
        'color': 'A2\nЛот · Fake',
        'categoryCode': 'ID',
        'stock': 90,
        'expiry': null,
      });
      expect(result, {
        BoxField.name: 'Шүдний материал',
        BoxField.barcode: '00001',
        BoxField.reference: 'A-1',
      });
      expect(
        parseBoxMessage('Header\n${boxSummary(result)}\nPrice · 12'),
        result,
      );
      expect(() => parseBoxMessage('Лот · A\nЛот · B'), throwsFormatException);
    },
  );
  test(
    'Conflicting photos and service failures do not yield partial drafts',
    () async {
      await expectLater(
        read({'multiple': true, 'name': 'One'}),
        throwsA(isA<BoxReadError>()),
      );
      for (final code in [401, 429, 502]) {
        await expectLater(
          read({'name': 'Partial'}, status: code),
          throwsA(isA<BoxReadError>()),
        );
      }
      await expectLater(readBoxPhotos('', [jpeg]), throwsFormatException);
      await expectLater(
        readBoxPhotos('key', List.filled(5, jpeg)),
        throwsFormatException,
      );
      await expectLater(
        http.runWithClient(
          () => readBoxPhotos('key', [jpeg]),
          () => MockClient((_) async => http.Response('invalid', 200)),
        ),
        throwsFormatException,
      );
    },
  );
}
