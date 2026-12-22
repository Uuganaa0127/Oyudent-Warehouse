/// The warehouse API historically provided one free-text field. Preserve old
/// text on a no-op edit and use readable sections for two-language records.
class ProductDescriptions {
  final String mn, en;
  const ProductDescriptions({this.mn = '', this.en = ''});

  static final _mnLetters = RegExp('[А-Яа-яЁёӨөҮү]');
  static final _enLetters = RegExp('[a-zA-Z]');
  static const _mnKeys = [
    'mnDescription',
    'descriptionMn',
    'description_mn',
    'mn_description',
  ];
  static const _enKeys = [
    'enDescription',
    'descriptionEn',
    'description_en',
    'en_description',
  ];
  factory ProductDescriptions.read(Map data) {
    String first(List<String> keys) {
      for (final key in keys) {
        if (data[key] is String && (data[key] as String).trim().isNotEmpty)
          return (data[key] as String).trim();
      }
      return '';
    }

    final text = first(['description']).replaceAll('\r\n', '\n');
    final mn = first(_mnKeys), en = first(_enKeys);
    final sections = RegExp(
      r'^MN:\s*(.*?)\n\nEN:\s*(.*)$',
      dotAll: true,
    ).firstMatch(text);
    if (sections != null)
      return ProductDescriptions(
        mn: mn.isNotEmpty ? mn : sections[1]!.trim(),
        en: en.isNotEmpty ? en : sections[2]!.trim(),
      );
    // Up to 1.5 the two descriptions were joined with a blank line.
    if (_mnLetters.hasMatch(text)) {
      final blocks = text.split(RegExp(r'\n\s*\n'));
      final lastMn = blocks.lastIndexWhere(_mnLetters.hasMatch);
      final trailing = blocks.skip(lastMn + 1).join('\n\n');
      if (_enLetters.hasMatch(trailing)) {
        return ProductDescriptions(
          mn: mn.isNotEmpty ? mn : blocks.take(lastMn + 1).join('\n\n'),
          en: en.isNotEmpty ? en : trailing,
        );
      }
    }
    final english = _enLetters.hasMatch(text) && !_mnLetters.hasMatch(text);
    return ProductDescriptions(
      mn: mn.isNotEmpty ? mn : (english ? '' : text),
      en: en.isNotEmpty ? en : (english ? text : ''),
    );
  }

  Map<String, dynamic> fields(Map? prior) {
    final before = ProductDescriptions.read(prior ?? const {});
    if (prior != null && mn == before.mn && en == before.en) return {};
    return {
      'description': mn.isEmpty
          ? en
          : en.isEmpty
          ? mn
          : 'MN: $mn\n\nEN: $en',
      for (final key in _mnKeys)
        if (prior?.containsKey(key) == true) key: mn,
      for (final key in _enKeys)
        if (prior?.containsKey(key) == true) key: en,
    };
  }
}
