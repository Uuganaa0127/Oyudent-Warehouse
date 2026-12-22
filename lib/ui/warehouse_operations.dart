part of '../main.dart';

String _opsDate(DateTime d) => d.toIso8601String().split('T').first;

class _OperationsHub extends StatelessWidget {
  const _OperationsHub({
    super.key,
    required this.refresh,
    required this.book,
    required this.products,
    required this.userName,
    required this.api,
    required this.stock,
    required this.catalog,
    required this.branches,
    required this.branchId,
  });

  final VoidCallback refresh;
  final _CountBook book;

  Future<void> shelves(
    BuildContext context, {
    bool count = false,
    bool history = false,
  }) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ShelfPage(
          api: api,
          branch: branchId,
          stock: stock,
          branches: branches,
          count: count,
          history: history,
        ),
      ),
    );
    if (context.mounted) refresh();
  }

  final List<Product> products;
  String get location {
    final b = branches.where((e) => e['id'].toString() == branchId).firstOrNull;
    return (b?['name'] ?? b?['branch_name'] ?? branchId).toString();
  }

  Future<void> startCount(BuildContext context, String query, bool missing) =>
      Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              _QuickCount(hub: this, initial: query, missing: missing),
        ),
      );
  final String userName, branchId;
  final OyudentApi api;
  final List<Map<String, dynamic>> stock, branches, catalog;

  void trace(BuildContext context, [String? lot]) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Цувралын мөрдөлт')),
        body: SafeArea(
          child: _TraceView(hub: this, initialLot: lot),
        ),
      ),
    ),
  );

  void expiry(BuildContext context) {
    var days = 30;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Хугацааны хяналт')),
          body: SafeArea(
            child: StatefulBuilder(
              builder: (_, update) => ListView(
                padding: const EdgeInsets.all(16),
                children: _expiryWidgets(
                  stock,
                  days,
                  (v) => update(() => days = v),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      for (final action in [
        (
          Icons.fact_check_outlined,
          'Шуурхай тооллого',
          'Бараа тоолох, зөрүү шалгах, CSV татах',
          () => startCount(context, '', false),
        ),
        (
          Icons.inventory_outlined,
          'Тавиурын тооллого',
          'Тоолсон хэмжээг системийн түүхэнд бүртгэх',
          () => shelves(context, count: true),
        ),
        (
          Icons.add_a_photo_outlined,
          'Барааны хүсэлт',
          'Хайрцгийн зураг болон лотын дугаар',
          () => startCount(context, '', true),
        ),
        (
          Icons.event_outlined,
          'Хугацааны хяналт',
          'Дуусах хугацаа, эхэлж олгох лот',
          () => expiry(context),
        ),
        (
          Icons.travel_explore,
          'Цувралын мөрдөлт',
          'Салбарын үлдэгдэл ба хүргэгдсэн захиалга',
          () => trace(context),
        ),
        (
          Icons.shelves,
          'Тавиурын байршил',
          'Тавиур, QR шошго, бараа шилжүүлэх',
          () => shelves(context),
        ),
        (
          Icons.history,
          'Барааны хөдөлгөөн',
          'Байршлын өөрчлөлт, тооллогын түүх',
          () => shelves(context, history: true),
        ),
      ])
        Card(
          shape: _panelShape,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            leading: Icon(action.$1, color: _accent),
            title: Text(action.$2),
            subtitle: Text(action.$3),
            trailing: const Icon(Icons.chevron_right),
            onTap: action.$4,
          ),
        ),
    ],
  );
}
