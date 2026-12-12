part of '../main.dart';

String _opsDate(DateTime d) => d.toIso8601String().split('T').first;

class _DemoLot {
  _DemoLot(
    this.name,
    this.sku,
    this.lot,
    this.shelf,
    this.quantity,
    this.expiry,
  );
  final String name, sku, lot;
  String shelf;
  int quantity;
  final DateTime expiry;
  int revision = 0;

  Map<String, dynamic> get row => {
    'product_name': name,
    'sku': sku,
    'lot_number': lot,
    'quantity': quantity,
    'expiration_date': _opsDate(expiry),
    'warehouse_name': shelf,
  };
}

class _CountRecord {
  _CountRecord(this.item, this.counted, this.worker)
    : expected = item.quantity,
      revision = item.revision;
  final _DemoLot item;
  final int counted, expected, revision;
  final String worker;
  String status = 'Хянагдаж байна';
  bool get pending => status == 'Хянагдаж байна';
}

typedef _ExampleMove = ({
  _DemoLot item,
  String kind,
  String doc,
  String actor,
  DateTime time,
  int before,
  int after,
});

class _WarehouseExample {
  _WarehouseExample() {
    final now = DateTime.now();
    _DemoLot lot(
      String name,
      String sku,
      String id,
      String shelf,
      int qty,
      int days,
    ) => _DemoLot(name, sku, id, shelf, qty, now.add(Duration(days: days)));
    lots = [
      lot('Уян композит A2', 'FLOW-A2', 'L-A201', 'A-02-03', 12, 18),
      lot('Уян композит A2', 'FLOW-A2', 'L-A202', 'B-01-02', 4, 72),
      lot('Уян композит A1', 'FLOW-A1', 'L-A101', 'A-02-03', 28, 125),
      lot('Хэвний силикон', 'SIL-01', 'L-S301', 'C-01-01', 3, -4),
      lot('Шүдний цемент', 'CEM-02', 'L-C145', 'A-02-03', 9, 42),
      lot('Зүлгүүрийн диск', 'DISC-12', 'L-D416', 'B-01-02', 24, 210),
      lot('Адгезив 5 мл', 'BOND-05', 'L-B052', 'C-01-01', 5, 25),
      lot('Түр ломбо', 'TEMP-01', 'L-T106', 'B-01-02', 16, 128),
    ];
    for (final l in lots) {
      final received = l == lots.first ? l.quantity + 3 : l.quantity;
      moves.add((
        item: l,
        kind: 'Орлого',
        doc: 'EX-IN-${moves.length + 1}',
        actor: 'Жишээ нярав',
        time: now.subtract(const Duration(days: 7)),
        before: 0,
        after: received,
      ));
    }
    moves.add((
      item: lots.first,
      kind: 'Борлуулалт',
      doc: 'EX-OUT-1',
      actor: 'Жишээ эмнэлэг',
      time: now.subtract(const Duration(days: 2)),
      before: 15,
      after: 12,
    ));
  }
  late final List<_DemoLot> lots;
  final counts = <_CountRecord>[];
  final moves = <_ExampleMove>[];
  static const shelves = ['A-02-03', 'B-01-02', 'C-01-01'];
  // Example purchasing assumptions per SKU: daily demand, lead time, safety stock, open PO.
  static const planning = {
    'FLOW-A2': (daily: 2, days: 14, buffer: 4, ordered: 5),
    'FLOW-A1': (daily: 1, days: 14, buffer: 3, ordered: 0),
    'SIL-01': (daily: 1, days: 7, buffer: 2, ordered: 2),
    'CEM-02': (daily: 1, days: 10, buffer: 2, ordered: 4),
    'DISC-12': (daily: 3, days: 7, buffer: 6, ordered: 0),
    'BOND-05': (daily: 1, days: 10, buffer: 1, ordered: 0),
    'TEMP-01': (daily: 1, days: 7, buffer: 3, ordered: 0),
  };
  void receive(Map<_DemoLot, int> lines, String user) {
    final now = DateTime.now();
    final number =
        moves
            .where((m) => m.kind == 'Орлого')
            .map((m) => m.doc)
            .toSet()
            .length +
        1;
    for (final entry in lines.entries) {
      final lot = entry.key;
      final before = lot.quantity;
      lot.quantity += entry.value;
      lot.revision++;
      moves.add((
        item: lot,
        kind: 'Орлого',
        doc: 'EX-IN-$number',
        actor: user,
        time: now,
        before: before,
        after: lot.quantity,
      ));
    }
  }

  void approve(_CountRecord count, String user) {
    if (!count.pending) return;
    if (count.revision != count.item.revision) {
      count.status = 'Үлдэгдэл өөрчлөгдсөн · дахин тоолно';
      return;
    }
    final lot = count.item;
    if (lot.quantity != count.counted) {
      moves.add((
        item: lot,
        kind: 'Тооллогын зөрүү',
        doc: 'EX-CNT-${counts.indexOf(count) + 1}',
        actor: user,
        time: DateTime.now(),
        before: lot.quantity,
        after: count.counted,
      ));
      lot.quantity = count.counted;
      lot.revision++;
    }
    count.status = 'Баталсан · $user';
  }
}
