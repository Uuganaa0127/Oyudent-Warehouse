part of '../main.dart';

class _BoxRequest {
  _BoxRequest({
    required this.branch,
    required this.worker,
    required this.code,
    required this.fields,
    required this.shelf,
    required this.photos,
  });
  final String branch, worker, code, shelf;
  final BoxValues fields;
  final List<Uint8List> photos;
  final time = DateTime.now();
  String status = '';
  String get message => [
    'Бараа бүртгүүлэх хүсэлт',
    '$branch · $worker',
    '${_opsDate(time)} ${time.toIso8601String().substring(11, 16)}',
    if (shelf.isNotEmpty) 'Байршил · $shelf',
    if (code.isNotEmpty) 'Бараа / код · $code',
    if (fields.isNotEmpty) boxSummary(fields),
  ].join('\n');
}

Future<bool> _deliverRequest(
  BuildContext context,
  _BoxRequest request,
  bool share,
) async {
  try {
    final result = await deliverBox(request.message, request.photos, share);
    if (result == 'cancel') return false;
    if (result == 'shared' || result == 'download') {
      request.status = result == 'shared'
          ? 'Хуваалцах цэс рүү дамжуулсан'
          : 'Зураг татсан · Та өөрөө илгээнэ';
      return true;
    }
  } catch (_) {
    /* Keep the form and its photos available for retry. */
  }
  if (context.mounted)
    _notice(
      context,
      share
          ? 'Хуваалцаж чадсангүй. Зургаар татаж илгээнэ үү.'
          : 'Зургийг татаж чадсангүй. Дахин оролдоно уу.',
      failed: true,
    );
  return false;
}

class _BoxForm extends StatefulWidget {
  const _BoxForm({
    required this.products,
    this.registration = false,
    this.api,
    this.branchId,
    this.branch = '',
    this.worker = '',
    this.query = '',
    this.shelf = '',
  });
  final String branch, worker, query, shelf;
  final Iterable<Product> products;
  final bool registration;
  final OyudentApi? api;
  final String? branchId;
  @override
  State<_BoxForm> createState() => _BoxFormState();
}

class _BoxFormState extends State<_BoxForm> {
  late final code = TextEditingController(text: widget.query);
  final inputs = {for (final f in BoxField.values) f: TextEditingController()};
  final apiKey = TextEditingController(
    text: kIsWeb ? '' : Platform.environment['MOONSHOT_API_KEY'] ?? '',
  );
  final message = TextEditingController();
  bool detailed = false, reading = false;
  final extracted = <BoxField>{};
  BoxValues get values => {
    for (final item in inputs.entries)
      if (item.value.text.trim().isNotEmpty)
        item.key: item.key == BoxField.expiry
            ? _normalizedExpiry(item.value.text) ?? item.value.text.trim()
            : item.value.text.trim(),
  };
  void clearExtracted() {
    for (final f in extracted) {
      inputs[f]!.clear();
    }
    extracted.clear();
    error = null;
  }

  void apply(BoxValues data, {required bool fromPhotos}) {
    final date = data[BoxField.expiry];
    if (date != null) {
      final normalized = _normalizedExpiry(date);
      if (normalized == null) {
        data.remove(BoxField.expiry);
      } else {
        data[BoxField.expiry] = normalized;
      }
    }
    if (data.isEmpty) throw const FormatException();
    setState(() {
      clearExtracted();
      for (final item in data.entries) {
        final controller = inputs[item.key]!;
        if (controller.text.trim().isNotEmpty) continue;
        controller.text = item.value;
        if (fromPhotos) extracted.add(item.key);
      }
      detailed = true;
    });
  }

  Future<void> recognize() async {
    if (apiKey.text.trim().isEmpty) {
      setState(() => error = 'Kimi API түлхүүрээ оруулна уу.');
      return;
    }
    setState(() {
      error = null;
      busy = reading = true;
    });
    try {
      final data = await readBoxPhotos(apiKey.text, photos);
      if (mounted) apply(data, fromPhotos: true);
    } on BoxReadError catch (e) {
      error = e.message;
    } on FormatException {
      error = 'Шошгыг уншиж чадсангүй. Илүү тод зураг сонгох эсвэл гараар бөглөнө үү.';
    } catch (_) {
      error = 'Kimi-тэй холбогдож чадсангүй. Дахин оролдох эсвэл гараар бөглөнө үү.';
    } finally {
      if (mounted) setState(() => busy = reading = false);
    }
  }

  (String?, String?, String?)? lastSearch;
  List<String> lastMatches = [];
  List<String> matches() {
    final fields = values;
    final search = (
      fields[BoxField.name],
      fields[BoxField.reference],
      fields[BoxField.barcode],
    );
    if (search != lastSearch) {
      lastSearch = search;
      lastMatches = _catalogMatches(fields);
    }
    return lastMatches;
  }

  List<String> _catalogMatches(BoxValues fields) {
    final codes = [
      fields[BoxField.barcode],
      fields[BoxField.reference],
    ].whereType<String>().map((s) => s.toLowerCase()).toSet();
    final name = fields[BoxField.name]?.toLowerCase();
    if (codes.isEmpty && name == null) return [];
    final found = <String>{};
    for (final p in widget.products) {
      final row = p.apiStock;
      final terms = [
        p.reference,
        p.barcode,
        row?['code'],
        row?['sku'],
        row?['product_code'],
        row?['refNumber'],
        row?['ref_number'],
        row?['barCode'],
        for (final v in _asMapList(row?['variants'])) ...[
          v['sku'],
          v['barcode'],
          v['barCode'],
        ],
      ];
      if (terms.any(
            (v) => codes.contains(v?.toString().trim().toLowerCase()),
          ) ||
          (name != null &&
              [
                p.name,
                row?['name'],
                row?['product_name'],
              ].any((v) => v?.toString().trim().toLowerCase() == name))) {
        found.add(
          [
            p.name,
            p.reference,
            p.barcode,
          ].where((s) => s.isNotEmpty).join(' · '),
        );
        if (found.length == 3) break;
      }
    }
    return found.toList();
  }

  final photos = <Uint8List>[];
  bool busy = false;
  String? error;
  @override
  void dispose() {
    code.dispose();
    for (final c in inputs.values) {
      c.dispose();
    }
    message.dispose();
    apiKey.dispose();
    super.dispose();
  }

  Future<void> add(bool camera) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final picked = await pickBoxPhotos(camera, 4 - photos.length);
      if (!mounted) return;
      if (picked.length + photos.length > 4) throw const FormatException();
      if (picked.isNotEmpty) clearExtracted();
      photos.addAll(picked);
    } catch (_) {
      error = 'Зураг нэмж чадсангүй. 20 МБ хүртэлх JPG эсвэл PNG зураг сонгоно уу. Нийт 4 хүртэл зураг оруулна.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  _BoxRequest draft() => _BoxRequest(
    branch: widget.branch,
    worker: widget.worker,
    code: code.text.trim(),
    fields: values,
    shelf: widget.shelf,
    photos: List.unmodifiable(photos),
  );

  Future<void> copyMessage() async {
    try {
      await Clipboard.setData(ClipboardData(text: draft().message));
      if (mounted) _notice(context, 'Хүсэлтийн текстийг хууллаа.');
    } catch (_) {
      if (mounted) _notice(context, 'Хуулж чадсангүй.', failed: true);
    }
  }

  final nonce = List.generate(
    16,
    (_) => math.Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  Future<void> sendToAdmin() async {
    if (busy || photos.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final request = draft();
      if (!request.fields.containsKey(BoxField.barcode)) {
        final detected = await boxBarcode(request.photos);
        if (detected != null) request.fields[BoxField.barcode] = detected;
      }
      if (!mounted) return;
      final result = await widget.api!.boxRequests(
        payload: {
          'action': 'submit',
          'branch': widget.branchId,
          'nonce': nonce,
          'code': request.code,
          'shelf': request.shelf,
          'fields': {
            for (final entry in request.fields.entries)
              entry.key.name: entry.value,
          },
          'photos': request.photos.map(base64Encode).toList(),
        },
      );
      if (result['id'] is! int) throw const FormatException();
      request.status = 'Админд илгээсэн · #${result["id"]}';
      if (mounted) Navigator.pop(context, request);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        _notice(
          context,
          'Хүсэлт илгээж чадсангүй. Холболтоо шалгаад дахин оролдоно уу.',
          failed: true,
        );
      }
    }
  }

  Future<void> submit(bool share) async {
    if (busy || (!widget.registration && photos.isEmpty)) return;
    final fields = values;
    final date = fields[BoxField.expiry];
    if (date != null && _normalizedExpiry(date) == null) return;
    setState(() => busy = true);
    final result = draft();
    if (widget.registration) {
      Navigator.pop(context, result);
      return;
    }
    final ok = await _deliverRequest(context, result, share);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, result);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = matches();
    final expiry = inputs[BoxField.expiry]!.text.trim();
    final invalid = expiry.isNotEmpty && _normalizedExpiry(expiry) == null;
    final disabled = busy || invalid || photos.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.registration ? 'Хүсэлтээс бөглөх' : 'Барааны хүсэлт',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.registration) ...[
                    TextField(
                      controller: message,
                      enabled: !busy,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Хүсэлтийн текстийг энд хуулна уу',
                      ),
                      onChanged: (_) => setState(() => error = null),
                    ),
                    if (message.text.trim().isNotEmpty)
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () {
                                try {
                                  apply(
                                    parseBoxMessage(message.text),
                                    fromPhotos: false,
                                  );
                                  message.clear();
                                } on FormatException {
                                  setState(
                                    () => error = 'Хүсэлтийн мэдээлэл олдсонгүй. Хайрцгийн зураг сонгоно уу.',
                                  );
                                }
                              },
                        child: const Text('Текстээс бөглөх'),
                      ),
                    const SizedBox(height: 8),
                    const Text('Эсвэл хүлээн авсан зургаа сонгоно уу.'),
                  ] else
                    Text(
                      [
                        widget.branch,
                        widget.shelf,
                        widget.worker,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: const TextStyle(color: _subtle),
                    ),
                  const SizedBox(height: 14),
                  Card(
                    shape: _panelShape,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Хайрцгийн зураг (${photos.length}/4)',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Нэр, баркод, шошго тод харагдах 1–4 зураг хавсаргана уу.',
                            style: TextStyle(color: _subtle),
                          ),
                          const SizedBox(height: 12),
                          if (photos.isNotEmpty)
                            _PhotoGrid(
                              photos: photos,
                              remove: busy
                                  ? null
                                  : (i) => setState(() {
                                      photos.removeAt(i);
                                      clearExtracted();
                                    }),
                            ),
                          if (photos.length < 4) ...[
                            if (hasBoxCamera)
                              FilledButton.tonalIcon(
                                onPressed: busy ? null : () => add(true),
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: const Text('Зураг авах'),
                              ),
                            OutlinedButton.icon(
                              onPressed: busy ? null : () => add(false),
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                              ),
                              label: const Text('Зураг сонгох'),
                            ),
                          ],
                          if (photos.isNotEmpty &&
                              (widget.registration ||
                                  !OyudentApi.inboxEnabled)) ...[
                            const Divider(height: 24),
                            const Text(
                              'AI-аар бөглөхөд сонгосон зургууд Kimi рүү илгээгдэнэ. Түлхүүрийг хадгалахгүй.',
                              style: TextStyle(color: _subtle),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: apiKey,
                              enabled: !busy,
                              obscureText: true,
                              enableSuggestions: false,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: 'Kimi API түлхүүр',
                                prefixIcon: Icon(Icons.key),
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              onPressed: busy ? null : recognize,
                              icon: const Icon(Icons.auto_awesome_outlined),
                              label: Text(
                                reading
                                    ? 'Шошго уншиж байна…'
                                    : 'AI-аар бөглөх',
                              ),
                            ),
                          ],
                          if (busy) const LinearProgressIndicator(),
                          if (error != null)
                            Text(
                              error!,
                              style: const TextStyle(color: errorInk),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!widget.registration)
                    TextField(
                      controller: code,
                      enabled: !busy,
                      decoration: const InputDecoration(
                        labelText: 'Нэр эсвэл код (заавал биш)',
                      ),
                    ),
                  if (!detailed)
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => setState(() => detailed = true),
                      icon: const Icon(Icons.edit_note),
                      label: const Text('Мэдээллийг гараар бөглөх'),
                    )
                  else ...[
                    const SizedBox(height: 14),
                    Text(
                      'Барааны мэдээлэл',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Text(
                      'Шошготой тулгаж шалгаад засна уу. Гараар оруулсан утга өөрчлөгдөхгүй.',
                    ),
                    if (found.isNotEmpty)
                      Card(
                        color: warningSurface,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            [
                              'Бүртгэлтэй бараатай таарч байна. Давхардлыг шалгана уу.',
                              ...found,
                            ].join('\n'),
                            style: const TextStyle(color: ink),
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  _ProductFields(
                    children: [
                      for (final f in BoxField.values)
                        if (detailed ||
                            f == BoxField.lot ||
                            f == BoxField.expiry)
                          TextField(
                            key: ValueKey(f),
                            controller: inputs[f],
                            enabled: !busy,
                            maxLength: 160,
                            onChanged: (_) =>
                                setState(() => extracted.remove(f)),
                            decoration: InputDecoration(
                              counterText: '',
                              labelText: f == BoxField.lot
                                  ? 'Лотын дугаар (заавал биш)'
                                  : f.label,
                              hintText: f == BoxField.expiry
                                  ? 'YYYY-MM эсвэл YYYY-MM-DD'
                                  : null,
                              errorText: f == BoxField.expiry && invalid
                                  ? 'YYYY-MM эсвэл YYYY-MM-DD'
                                  : null,
                              suffixIcon: extracted.contains(f)
                                  ? const Icon(
                                      Icons.auto_awesome_outlined,
                                      size: 17,
                                    )
                                  : null,
                            ),
                          ),
                    ],
                  ),
                  if (widget.registration) ...[
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy || invalid || values.isEmpty
                          ? null
                          : () => submit(false),
                      child: const Text('Бүртгэлийн маягтад оруулах'),
                    ),
                  ] else ...[
                    const SizedBox(height: 18),
                    if (OyudentApi.inboxEnabled) ...[
                      const Text(
                        'Зургийг агуулахын админ хүлээн авна. AI идэвхтэй үед шошгыг Kimi автоматаар уншина.',
                        style: TextStyle(color: _subtle),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: disabled ? null : sendToAdmin,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(busy ? 'Илгээж байна…' : 'Админд илгээх'),
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      Text(
                        canShareBox
                            ? 'Хуваалцах цэснээс хүлээн авагчаа сонгоно уу. Системд автоматаар илгээгдэхгүй.'
                            : 'Хүсэлт болон зургаа нэг JPG файл болгож татаад хариуцсан ажилтанд илгээнэ үү.',
                        style: const TextStyle(color: _subtle),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (values.isNotEmpty)
                      TextButton.icon(
                        onPressed: disabled ? null : copyMessage,
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Хүсэлтийн текст хуулах'),
                      ),
                    if (canShareBox)
                      FilledButton.icon(
                        onPressed: disabled ? null : () => submit(true),
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('Бусад апп руу хуваалцах'),
                      ),
                    OutlinedButton.icon(
                      onPressed: disabled ? null : () => submit(false),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Хүсэлтийг зургаар татах'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({required this.photos, this.remove});
  final List<Uint8List> photos;
  final ValueChanged<int>? remove;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (int i = 0; i < photos.length; i++)
        Stack(
          children: [
            InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => Dialog(
                  backgroundColor: Colors.black,
                  child: Stack(
                    alignment: Alignment.topRight,
                    children: [
                      InteractiveViewer(
                        maxScale: 6,
                        child: Center(child: Image.memory(photos[i])),
                      ),
                      IconButton.filled(
                        tooltip: 'Хаах',
                        icon: const Icon(Icons.close, color: panelColor),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(
                  photos[i],
                  width: 110,
                  height: 110,
                  fit: BoxFit.cover,
                  cacheWidth: 260,
                ),
              ),
            ),
            if (remove != null)
              Positioned(
                right: 0,
                top: 0,
                child: IconButton.filled(
                  tooltip: 'Зураг хасах',
                  onPressed: () => remove!(i),
                  icon: const Icon(Icons.close, size: 18, color: panelColor),
                ),
              ),
          ],
        ),
    ],
  );
}

class _RequestList extends StatefulWidget {
  const _RequestList({required this.requests, required this.onAdd});
  final List<_BoxRequest> requests;
  final VoidCallback onAdd;
  @override
  State<_RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<_RequestList> {
  bool busy = false;
  Future<void> send(_BoxRequest r, bool share) async {
    setState(() => busy = true);
    await _deliverRequest(context, r, share);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.all(16),
    itemCount: widget.requests.length + 1,
    itemBuilder: (_, i) {
      if (i == 0)
        return Column(
          children: [
            FilledButton.tonalIcon(
              onPressed: widget.onAdd,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Шинэ хүсэлт'),
            ),
            const SizedBox(height: 12),
            if (widget.requests.isEmpty)
              const Text('Энэ удаагийн тооллогод хүсэлт алга.'),
          ],
        );
      final r = widget.requests[i - 1];
      return Card(
        shape: _panelShape,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.status,
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(r.message),
              const SizedBox(height: 10),
              _PhotoGrid(photos: r.photos),
              Wrap(
                children: [
                  if (canShareBox)
                    TextButton(
                      onPressed: busy ? null : () => send(r, true),
                      child: const Text('Хуваалцах'),
                    ),
                  TextButton(
                    onPressed: busy ? null : () => send(r, false),
                    child: const Text('Зургаар татах'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
