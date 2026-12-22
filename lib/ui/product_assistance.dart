part of '../main.dart';

class _ProductPreferences extends StatefulWidget {
  const _ProductPreferences({required this.tools, required this.initial});
  final ProductTools tools;
  final _Row initial;
  @override
  State<_ProductPreferences> createState() => _ProductPreferencesState();
}

class _ProductPreferencesState extends State<_ProductPreferences> {
  late _Row prefs = widget.initial;
  bool busy = false;
  String? error;
  Future<void> _toggle(String field, bool value) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.tools.call('pcSettings', {
        'ai': prefs['ai'],
        'internet': prefs['internet'],
        field: value,
      });
      if (mounted) setState(() => prefs = result);
    } catch (e) {
      if (mounted) setState(() => error = _pcMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      insetPadding: const EdgeInsets.all(16),
      title: const Text('AI ба холболт'),
      content: SizedBox(
        width: 410,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'AI нь энэ компьютер дээр орчуулна. Вэб хайлтыг тусад нь асаана.',
                style: TextStyle(color: muted, fontSize: 13),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Энэ компьютерын AI'),
                subtitle: Text(
                  prefs['eligible'] == true
                      ? (prefs['gpu'] ?? 'NVIDIA RTX')
                      : prefs['reason'] ??
                            'NVIDIA RTX 3060 ба түүнээс дээш шаардлагатай.',
                ),
                value: prefs['ai'] == true,
                onChanged: busy || prefs['eligible'] != true
                    ? null
                    : (v) => _toggle('ai', v),
              ),
              if (prefs['ai'] == true)
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          try {
                            await widget.tools.open('model');
                          } catch (e) {
                            if (mounted) setState(() => error = _pcMessage(e));
                          }
                        },
                  icon: const Icon(Icons.memory_outlined),
                  label: const Text('Орчуулгын загвар'),
                ),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Вэб хайлт ба таталт'),
                subtitle: const Text(
                  'AI-аас тусдаа. Хайлт эхлүүлэхэд барааны мэдээллийг вэбээс хайна. Загвар татахад мөн ашиглана.',
                ),
                value: prefs['internet'] == true,
                onChanged: busy ? null : (v) => _toggle('internet', v),
              ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Text(error!, style: const TextStyle(color: errorInk)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, prefs),
          child: const Text('Хаах'),
        ),
      ],
    ),
  );
}

String _pcMessage(Object e) => e is FormatException
    ? e.message
    : 'Компьютерын үйлчилгээг шалгаад дахин оролдоно уу.';

extension _ProductAssistance on _ProductCreateDialogState {
  bool get offline => widget.apiToken.isEmpty;
  bool get localPending => saving || pcBusy;

  Future<void> _runPC(Future<void> Function() task) async {
    if (localPending) return;
    _update(() {
      pcBusy = true;
      pcMessage = null;
    });
    try {
      await task();
    } catch (e) {
      if (mounted) _update(() => pcMessage = _pcMessage(e));
    } finally {
      if (mounted) _update(() => pcBusy = false);
    }
  }

  String _selection(List<_Row> options, String? code) {
    final r = options.where((r) => _codeOf(r) == code).firstOrNull;
    return (r?['name'] ?? r?['mn_name'] ?? r?['mnName'] ?? code ?? '')
        .toString();
  }

  _Row _textData() => {
    'title': name.text.trim(),
    'mnName': mongolianName.text.trim(),
    'ref': code.text.trim(),
    'brand': _selection(suppliers, supplierCode),
    'category': _selection(categories, categoryCode),
    'mn': description.text.trim(),
    'en': english.text.trim(),
    'source': source.text.trim(),
    'url': productURL,
    'packaging': packaging.text.trim(),
    'dimensions': dimensions.text.trim(),
  };

  Future<void> _translate() async {
    final before = _textData();
    if (source.text.trim().isEmpty) {
      final existing = [
        description.text.trim(),
        english.text.trim(),
      ].where((s) => s.isNotEmpty);
      if (existing.length == 1) before['source'] = existing.first;
    }
    if (name.text.trim().isEmpty || before['source'].isEmpty)
      throw const FormatException('Барааны нэр болон эх бичвэр оруулна уу.');
    final translation = await widget.tools!.call('translate', before);
    if (!mounted) return;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Орчуулгыг шалгах'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final pair in [
                  ('Монгол нэр', 'mnName'),
                  ('Монгол тайлбар', 'mn'),
                  ('Англи тайлбар', 'en'),
                ]) ...[
                  Text(
                    pair.$1,
                    style: const TextStyle(
                      color: aquaGlow,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  SelectableText(translation[pair.$2]?.toString() ?? '—'),
                  const SizedBox(height: 14),
                ],
                if (english.text.isNotEmpty ||
                    description.text.isNotEmpty ||
                    mongolianName.text.isNotEmpty)
                  const Text(
                    'Хэрэглэвэл өмнөх нэр, тайлбарыг солино.',
                    style: TextStyle(color: warningInk, fontSize: 13),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Болих'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Маягтад оруулах'),
          ),
        ],
      ),
    );
    if (result != true || !mounted) return;
    _update(() {
      generated = translation;
      if (source.text.trim().isEmpty) source.text = before['source'];
      mongolianName.text = translation['mnName'] ?? '';
      description.text = translation['mn'] ?? '';
      english.text = translation['en'] ?? '';
    });
  }

  void _applySuggestions(_Row result) {
    final suggested = <String>[];
    void empty(TextEditingController field, String key) {
      if (field.text.trim().isEmpty &&
          result[key]?.toString().trim().isNotEmpty == true)
        field.text = result[key].toString();
    }

    empty(name, 'title');
    empty(code, 'ref');
    empty(source, 'text');
    if (result['source'] is String &&
        result['source'].trim().isNotEmpty &&
        source.text.trim().isNotEmpty &&
        !source.text.contains(result['source'])) {
      source.text = [source.text.trim(), result['source'].trim()].join('\n');
    } else {
      empty(source, 'source');
    }
    empty(packaging, 'packaging');
    empty(dimensions, 'dimensions');
    if (variants.length == 1) empty(variants.first.barcode, 'barcode');
    final brand = (result['brand'] ?? '').toString().trim();
    if (brand.isNotEmpty && supplierCode == null) {
      supplierCode = offline
          ? brand
          : suppliers
                .where(
                  (r) =>
                      allowed(r) &&
                      [r['code'], r['name'], r['mn_name']].any(
                        (v) =>
                            v?.toString().trim().toLowerCase() ==
                            brand.toLowerCase(),
                      ),
                )
                .map(_codeOf)
                .where((s) => s.isNotEmpty)
                .toSet()
                .singleOrNull;
      if (supplierCode == null) suggested.add('Үйлдвэрлэгч · $brand');
      suggestionRevision++;
    }
    if (result['url'] != null) productURL = result['url'];
    pcMessage = [
      'Шинэ утгуудыг хадгалахаас өмнө шалгана уу.',
      ...suggested,
    ].join('\n');
  }

  Future<void> _readPhoto() async {
    final file = productImage ?? await _pickImage();
    if (file == null || file.bytes == null || !mounted) return;
    _update(() => productImage = file);
    final id = await widget.tools!.upload(file.name, file.bytes!);
    final fields = await widget.tools!.call('readLabel', {'file': id});
    if (!mounted || productImage != file) return;
    if ((fields['text'] ?? '').toString().trim().isEmpty)
      throw const FormatException('Шошгоны бичвэр уншигдсангүй.');
    _update(() => _applySuggestions(fields));
  }

  Future<void> _addFromTool(String action) async {
    final fields = await widget.tools!.open(action, {
      if (action == 'search') ...{
        'title': name.text,
        'ref': code.text,
        'url': productURL,
        'brand': _selection(suppliers, supplierCode),
        'packaging': packaging.text,
        'dimensions': dimensions.text,
      },
      if (action == 'spell') 'text': description.text,
      if (action == 'crop' && productImage?.bytes != null)
        'image': base64Encode(productImage!.bytes!),
    });
    if (!mounted || fields == null) return;
    if (fields.isEmpty) return;
    _update(() => _useToolFields(fields, action));
  }

  void _useToolFields(_Row fields, String action) {
    if (action == 'spell') {
      if (fields['text'] != null) description.text = fields['text'];
      return;
    }
    if (fields['image'] != null) {
      final bytes = base64Decode(fields['image']);
      final file = PlatformFile(
        name: fields['name'] ?? 'product.png',
        size: bytes.length,
        bytes: bytes,
      );
      if (productImage == null || action == 'crop') {
        productImage = file;
      } else if (variants.isNotEmpty && variants.first.image == null) {
        variants.first.image = file;
      } else {
        pcMessage = 'Зураг сонгосон байна. Солих бол эхлээд хуучин зургийг арилгана уу.';
        return;
      }
    }
    _applySuggestions(fields);
  }

  Future<void> _quality() async {
    final response = await widget.tools!.call('quality', _textData());
    if (!mounted) return;
    final hints = _asMapList(response['hints']);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Тайлбар шалгах'),
        content: SingleChildScrollView(
          child: Text(
            hints.isEmpty
                ? 'Нэр, хэл, хэмжээсийн зөрүү илэрсэнгүй.'
                : hints.map((h) => h['message']).join('\n\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Хаах'),
          ),
        ],
      ),
    );
  }

  String? _trainingError() {
    if (source.text.trim().isEmpty)
      return 'Сургалтад батлахын тулд эх бичвэр оруулна уу.';
    if (mongolianName.text.trim().isEmpty ||
        !RegExp('[А-Яа-яЁёӨөҮү]').hasMatch(description.text) ||
        !RegExp('[a-zA-Z]').hasMatch(english.text)) {
      return 'Сургалтад батлахын тулд Монгол нэр болон хоёр хэлний тайлбарыг оруулна уу.';
    }
    return null;
  }

  Future<void> _saveLocal() async {
    if (approveTranslation && _trainingError() != null)
      throw FormatException(_trainingError()!);
    await _storeProduct();
    if (!mounted) return;
    _notice(
      context,
      approveTranslation
          ? 'Сургалтын жишээ хадгалагдлаа.'
          : 'Энэ компьютер дээр хадгаллаа.',
    );
    Navigator.pop(context, false);
  }

  Future<void> _storeProduct({String? productId}) async {
    if (name.text.trim().isEmpty)
      throw const FormatException('Барааны нэрийг оруулна уу.');
    final draft = widget.pcDraft;
    final payload = _textData();
    if (!widget.unassigned && draft != null) {
      payload['id'] = draft['id'];
      payload['revision'] = draft['revision'];
    }
    final files = <String>{};
    Future<String> picture(PlatformFile? file) async {
      if (file?.bytes == null) return '';
      final id = await widget.tools!.upload(file!.name, file.bytes!);
      files.add(id);
      return id;
    }

    await picture(productImage);
    final rows = <_Row>[];
    for (final v in variants) {
      rows.add({
        'barCode': v.barcode.text,
        'weight': v.weight.text,
        'unitCode': v.unitCode,
        'colorCode': v.colorCode,
        'sizeCode': v.sizeCode,
        'photoFile': await picture(v.image),
      });
    }
    if (!mounted) return;
    if (draft != null && !widget.unassigned)
      files.addAll((draft['photoFiles'] as List? ?? []).whereType<String>());
    await widget.tools!.call(
      productId != null
          ? 'approveRegistered'
          : approveTranslation
          ? 'approve'
          : 'save',
      {
        if (productId != null) 'productId': productId,
        ...payload,
        'categoryCode': categoryCode,
        'supplierCode': supplierCode,
        'photoFiles': files.toList(),
        'variants': rows,
        'confirmed': approveTranslation,
        if (generated != null) 'generated': generated,
      },
    );
  }

  Widget _descriptions() {
    Widget field(
      String label,
      String language,
      TextEditingController controller,
      Color accent,
    ) => TextField(
      controller: controller,
      minLines: 3,
      maxLines: 7,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        alignLabelWithHint: true,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixIcon: Padding(
          padding: const EdgeInsets.only(top: 12, right: 12),
          child: Text(
            language,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 64,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        _ProductFields(
          children: [
            field('Монгол тайлбар', 'MN', description, green),
            field('Англи тайлбар', 'EN', english, aquaGlow),
          ],
        ),
        if (widget.tools != null) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: localPending ? null : () => _runPC(_translate),
                icon: const Icon(Icons.translate_rounded, size: 18),
                label: Text(
                  widget.pcSettings?['ai'] == true
                      ? 'AI орчуулга'
                      : 'Хадгалсан орчуулга ашиглах',
                ),
              ),
              TextButton.icon(
                onPressed: localPending ? null : () => _runPC(_quality),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Тайлбар шалгах'),
              ),
              if (widget.pcSettings?['internet'] == true)
                TextButton(
                  onPressed: localPending
                      ? null
                      : () => _runPC(() => _addFromTool('spell')),
                  child: const Text('Зөв бичих дүрэм'),
                ),
            ],
          ),
          CheckboxListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            tileColor: approveTranslation ? activeSurface : deepSpaceMid,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            controlAffinity: ListTileControlAffinity.leading,
            value: approveTranslation,
            onChanged: localPending
                ? null
                : (v) => _update(() => approveTranslation = v == true),
            title: const Text(
              'AI сургалтад батлах',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Хянасан хоёр тайлбарыг энэ компьютерын сургалтын санд хадгална.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ),
          if (approveTranslation && source.text.trim().isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Text(
                '«Зураг, бичвэрээс бөглөх» хэсэгт эх бичвэр оруулна уу.',
                style: TextStyle(fontSize: 12, color: warningInk),
              ),
            ),
        ],
      ],
    );
  }

  Widget _assistance() => Material(
    color: activeSurface,
    borderRadius: BorderRadius.circular(12),
    child: ExpansionTile(
      key: const ValueKey('product-source'),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: const Icon(Icons.auto_awesome_outlined, color: green, size: 20),
      title: const Text(
        'Зураг, бичвэрээс бөглөх',
        style: TextStyle(
          fontSize: 14,
          color: green,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        widget.pcSettings?['ai'] == true
            ? 'AI асаалттай · Энэ компьютер'
            : 'Шошго, PDF, эх бичвэр',
        style: const TextStyle(fontSize: 12, color: muted),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: localPending ? null : () => _runPC(_readPhoto),
                icon: const Icon(Icons.document_scanner_outlined, size: 18),
                label: const Text('Шошго унших'),
              ),
              OutlinedButton.icon(
                onPressed: localPending
                    ? null
                    : () => _runPC(() => _addFromTool('pdf')),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('PDF-ээс авах'),
              ),
              if (productImage?.bytes != null)
                TextButton.icon(
                  onPressed: localPending
                      ? null
                      : () => _runPC(() => _addFromTool('crop')),
                  icon: const Icon(Icons.crop),
                  label: const Text('Зураг тайрах'),
                ),
              if (widget.pcSettings?['internet'] == true) ...[
                TextButton.icon(
                  onPressed: localPending
                      ? null
                      : () => _runPC(() => _addFromTool('search')),
                  icon: const Icon(Icons.travel_explore),
                  label: const Text('Вэбээс хайх'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: source,
          onChanged: approveTranslation ? (_) => _update(() {}) : null,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Эх бичвэр',
            hintText: 'Барааны нэр, REF, баркод эсвэл тайлбарыг хуулна уу',
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 6,
            children: [
              TextButton(
                onPressed: localPending
                    ? null
                    : () => _runPC(() async {
                        if (source.text.trim().isEmpty)
                          throw const FormatException(
                            'Шошгоны бичвэр оруулна уу.',
                          );
                        final result = await widget.tools!.call('labelFields', {
                          'text': source.text,
                        });
                        if (mounted) _update(() => _applySuggestions(result));
                      }),
                child: const Text('Хоосон талбар бөглөх'),
              ),
            ],
          ),
        ),
        _ProductFields(
          children: [
            TextField(
              controller: packaging,
              decoration: const InputDecoration(labelText: 'Савлагаа'),
            ),
            TextField(
              controller: dimensions,
              decoration: const InputDecoration(labelText: 'Хэмжээ'),
            ),
          ],
        ),
      ],
    ),
  );
}
