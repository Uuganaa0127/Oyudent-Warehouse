part of '../main.dart';

// Outgoing order items have a persisted note. Keep the printed lot and date
// there so POS clients can reprint it without modifying the warehouse lot.
final _expirySuffix = RegExp(
  r'(?:^|\n)\[Падааны дуусах огноо: (\d{4}-\d{2}(?:-\d{2})?)\]$',
);

String? _normalizedExpiry(String value) {
  final match = RegExp(r'^(\d{4})-(\d{1,2})(?:-(\d{1,2}))?$')
      .firstMatch(value.trim());
  if (match == null) return null;
  final year = int.parse(match[1]!), month = int.parse(match[2]!);
  if (year < 1000 || month < 1 || month > 12) return null;
  final prefix = '${match[1]}-${month.toString().padLeft(2, '0')}';
  if (match[3] == null) return prefix;
  final day = int.parse(match[3]!);
  if (day < 1 || day > DateTime(year, month + 1, 0).day) return null;
  return '$prefix-${day.toString().padLeft(2, '0')}';
}

// Treat printed dates as calendar values, even when the API adds a timezone.
// A legacy zero date in one field must not hide another valid spelling.
String _apiExpiry(Map? row, Iterable<String> fields) {
  for (final key in fields) {
    final raw = row?[key];
    if (raw is! String || raw.isEmpty) continue;
    final date = _normalizedExpiry(raw.trim().split(RegExp('[T ]')).first);
    if (date != null) return date;
  }
  return '';
}

String _lotExpiry(Map? stock) => _apiExpiry(stock, const [
  'expiration_date',
  'expirationDate',
  'expiry_date',
  'expiryDate',
  'expire_date',
  'expireDate',
  'expiry',
]);

// A catalogue date is a reference, never a physical lot reading.
String _variantExpiry(Map? row) => _apiExpiry(row, const [
  'variant_expiration_date',
  'variantExpirationDate',
  'variant_expiry_date',
  'variantExpiryDate',
]);

typedef _DispatchFields = ({String? lot, String? expiry});

final _lotSuffix = RegExp(r'(?:^|\n)\[Падааны лот: ([^\r\n]+)\]$');

String _stockLot(Map? row) => receiptBatchNumber(row);

({String note, _DispatchFields fields}) _readDispatchNote(dynamic value) {
  var note = value?.toString() ?? '';
  final dateMatch = _expirySuffix.firstMatch(note);
  final expiry = dateMatch == null ? null : _normalizedExpiry(dateMatch[1]!);
  if (expiry != null) note = note.substring(0, dateMatch!.start);
  final lotMatch = _lotSuffix.firstMatch(note);
  if (lotMatch != null) note = note.substring(0, lotMatch.start);
  return (note: note, fields: (expiry: expiry, lot: lotMatch?[1]));
}
