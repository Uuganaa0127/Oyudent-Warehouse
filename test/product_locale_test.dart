import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oyudent_warehouse/main.dart';
import 'package:oyudent_warehouse/services/product_tools.dart';
import 'package:oyudent_warehouse/services/product_descriptions.dart';

typedef RowData = Map<String, dynamic>;

class _Tools extends ProductTools {
  _Tools() : super('');
  var ai = false, web = false;
  final opened = <String>[];
  final writes = <RowData>[];
  RowData? draft;
  RowData get pc => {
    'ai': ai,
    'internet': web,
    'eligible': true,
    'gpu': 'RTX 3060',
  };
  @override
  Future<RowData> call(String action, [RowData fields = const {}]) async {
    switch (action) {
      case 'products':
        return {
          'pc': pc,
          'records': [if (draft != null) draft!],
          'approved': draft == null ? 0 : 1,
        };
      case 'draft':
        return draft!;
      case 'pcSettings':
        ai = fields['ai'] == true;
        web = fields['internet'] == true;
        return pc;
      case 'approve':
        writes.add(fields);
        draft = {
          ...fields,
          'id': 'pc-item',
          'revision': 1,
          'approved': '2026-12-22',
        };
        return {'id': 'pc-item'};
      case 'translate':
        expect(ai, isTrue);
        expect(fields['source'], 'Bonding resin');
        return {
          'mnName': 'Давирхай',
          'mn': 'Наалдуулагч давирхай',
          'en': 'Bonding resin',
        };
      default:
        fail('Unexpected action $action');
    }
  }

  @override
  Future<RowData?> open(String tool, [RowData payload = const {}]) async {
    opened.add(tool);
    if (tool == 'search') {
      expect(web, isTrue);
      expect(payload['query'], 'resin');
      return {
        'title': 'Dental resin',
        'ref': 'REF-91',
        'source': 'Bonding resin',
      };
    }
    return null;
  }
}

void main() {
  test('Single field and bilingual API entries retain both descriptions', () {
    for (final copy in const [
      ProductDescriptions(
        mn: 'Зуурах цемент.',
        en: 'Mixing cement.\n\nStore dry.',
      ),
      ProductDescriptions(mn: 'Цемент'),
      ProductDescriptions(en: 'Dental cement'),
      ProductDescriptions(),
    ]) {
      final saved = copy.fields(null);
      final restored = ProductDescriptions.read(saved);
      expect(restored.mn, copy.mn);
      expect(restored.en, copy.en);
      expect(restored.fields(saved), isEmpty);
    }
    final legacy = {'description': 'Шүдний цемент.\r\n\r\nDental cement.'};
    expect(ProductDescriptions.read(legacy).mn, 'Шүдний цемент.');
    expect(ProductDescriptions.read(legacy).en, 'Dental cement.');
    expect(ProductDescriptions.read(legacy).fields(legacy), isEmpty);
    final separate = {
      'descriptionMn': 'Шүдний цемент',
      'descriptionEn': 'Dental cement',
    };
    expect(ProductDescriptions.read(separate).en, 'Dental cement');
    final updated = const ProductDescriptions(
      mn: 'Цемент',
      en: 'Cement',
    ).fields(separate);
    expect(updated['descriptionEn'], 'Cement');
    expect(updated['descriptionMn'], 'Цемент');
  });

  for (final width in [360, 816, 1440]) {
    testWidgets(
      'Products tools, independent network gate and bilingual approval at $width',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width.toDouble(), 795);
        addTearDown(t.view.reset);
        await t.pumpWidget(const OyudentWarehouseApp());
        await t.pumpAndSettle();
        final theme = t.widget<MaterialApp>(find.byType(MaterialApp)).theme;
        final tools = _Tools();
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ProductsPage(
                groups: const [],
                warehouse: 'Local',
                branch: '',
                branches: const [],
                apiToken: '',
                tools: tools,
                stockFor: (_) => 0,
                onReload: () async => fail('Unexpected live action'),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        Future<void> tap(String label) async {
          final target = find.text(label);
          expect(target, findsOneWidget);
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }

        await tap('AI сургалт');
        await tap('Экспорт');
        expect(tools.opened, ['learning', 'export']);
        await tap('PC AI');
        await tap('Энэ компьютерын AI');
        await tap('Хаах');
        expect(tools.ai, isTrue);
        expect(tools.web, isFalse);
        await tap('Вэб хайлт');
        await tap('Хаах');
        expect(tools.opened, ['learning', 'export']);
        await t.enterText(find.byType(TextField).first, 'resin');
        await t.pumpAndSettle();
        await tap('Вэб хайлт');
        await tap('Вэб хайлт ба таталт');
        await tap('Хаах');
        expect(tools.opened.last, 'search');
        expect(find.text('Dental resin'), findsOneWidget);
        expect(find.text('Монгол тайлбар'), findsOneWidget);
        expect(find.text('Англи тайлбар'), findsOneWidget);
        await tap('AI орчуулга');
        await tap('Маягтад оруулах');
        expect(find.text('Наалдуулагч давирхай'), findsOneWidget);
        expect(find.text('Bonding resin'), findsOneWidget);
        await tap('AI сургалтад батлах');
        await tap('Баталж хадгалах');
        expect(tools.writes.single['mn'], 'Наалдуулагч давирхай');
        expect(tools.writes.single['en'], 'Bonding resin');
        expect(tools.writes.single['confirmed'], isTrue);
        await tap('Dental resin');
        expect(find.text('Наалдуулагч давирхай'), findsOneWidget);
        expect(find.text('Bonding resin'), findsOneWidget);
        expect(find.text('Баталж хадгалах'), findsOneWidget);
        await t.enterText(
          find.widgetWithText(TextField, 'Bonding resin'),
          'Edited resin',
        );
        await t.pumpAndSettle();
        expect(find.text('Ноорог хадгалах'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
