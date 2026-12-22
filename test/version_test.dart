import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:oyudent_warehouse/services/releases.dart';
import 'package:oyudent_warehouse/main.dart';

void main() {
  final current = WarehouseVersion.parse('1.2.0+3');
  Future<WarehouseRelease?> fetch({
    String tag = 'v1.10.0',
    int status = 200,
    String? link,
    bool draft = false,
    bool pre = false,
    String state = 'uploaded',
  }) => http.runWithClient(
    WarehouseRelease.latest,
    () => MockClient((request) async {
      expect(
        request.url.toString(),
        'https://api.github.com/repos/Uuganaa0127/Oyudent-Warehouse/releases/latest',
      );
      expect(request.headers.containsKey('Authorization'), isFalse);
      const file = 'Oyudent-Warehouse-1.10.0-Windows-x64.exe';
      return http.Response(
        jsonEncode({
          'tag_name': tag,
          'draft': draft,
          'prerelease': pre,
          'body': 'New features',
          'assets': [
            {
              'state': state,
              'name': file,
              'browser_download_url':
                  link ??
                  'https://github.com/Uuganaa0127/Oyudent-Warehouse/releases/download/v1.10.0/$file',
            },
          ],
        }),
        status,
      );
    }),
  );

  test(
    'Version numbers sort numerically and older builds never prompt',
    () async {
      for (final tag in ['v1.1.9', '1.2.0', '1.2.0+2', 'v1.2.0+3']) {
        expect((await fetch(tag: tag))!.newerThan(current), isFalse);
      }
      for (final tag in ['1.2.0+4', 'v1.10.0', '2.0.0']) {
        expect((await fetch(tag: tag))!.newerThan(current), isTrue);
      }
    },
  );

  test('Only stable official uploads produce a download link', () async {
    expect((await fetch())!.installer, isNotNull);
    expect(
      (await fetch(link: 'https://other.invalid/installer.exe'))!.installer,
      isNull,
    );
    expect((await fetch(state: 'new'))!.installer, isNull);
    expect((await fetch(tag: 'v1.11.0'))!.installer, isNull);
    await expectLater(fetch(pre: true), throwsFormatException);
    await expectLater(fetch(draft: true), throwsFormatException);
    await expectLater(fetch(tag: 'v2.0.0-beta.1'), throwsFormatException);
    await expectLater(fetch(tag: '../latest'), throwsFormatException);
    expect(await fetch(status: 404), isNull);
    await expectLater(fetch(status: 503), throwsStateError);
  });

  testWidgets('Login version and retry work on phone', (t) async {
    final version = WarehouseVersion.fromManifest(
      File('pubspec.yaml').readAsStringSync(),
    );
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    int checks = 0;
    await http.runWithClient(
      () async {
        await t.runAsync(() async {
          await t.pumpWidget(const MaterialApp(home: LoginPage()));
          await pumpEventQueue();
        });
        await t.pumpAndSettle();
        final button = find.text('v${version.name} · Шинэчлэлт шалгах');
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(find.textContaining('Build ${version.build}'), findsOneWidget);
        await t.tap(find.text('Дахин шалгах'));
        await t.pumpAndSettle();
        expect(find.textContaining('нийтэлсэн хувилбар'), findsOneWidget);
        expect(find.text('Windows x64 татах'), findsNothing);
        expect(t.takeException(), isNull);
      },
      () => MockClient(
        (request) async => http.Response('{}', ++checks == 1 ? 503 : 404),
      ),
    );
  });
}
