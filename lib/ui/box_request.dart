part of '../main.dart';

class _BoxRequest {
  _BoxRequest({
    required this.branch,
    required this.worker,
    required this.code,
    required this.lot,
    required this.shelf,
    required this.photos,
  });
  final String branch, worker, code, lot, shelf;
  final List<Uint8List> photos;
  final time = DateTime.now();
  String status = '';
  String get message => [
    'Бараа бүртгүүлэх хүсэлт',
    '$branch · $worker',
    '${_opsDate(time)} ${time.toIso8601String().substring(11, 16)}',
    if (shelf.isNotEmpty) 'Байршил · $shelf',
    if (code.isNotEmpty) 'Бараа / код · $code',
    if (lot.isNotEmpty) 'Лот · $lot',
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
    required this.branch,
    required this.worker,
    required this.query,
    required this.shelf,
  });
  final String branch, worker, query, shelf;
  @override
  State<_BoxForm> createState() => _BoxFormState();
}

class _BoxFormState extends State<_BoxForm> {
  late final code = TextEditingController(text: widget.query);
  final lot = TextEditingController();
  final photos = <Uint8List>[];
  bool busy = false;
  String? error;
  @override
  void dispose() {
    code.dispose();
    lot.dispose();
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
      photos.addAll(picked);
    } catch (_) {
      error = 'Зураг нэмж чадсангүй. 20 МБ хүртэлх JPG эсвэл PNG зураг сонгоно уу. Нийт 4 хүртэл зураг оруулна.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit(bool share) async {
    if (busy || photos.isEmpty) return;
    setState(() => busy = true);
    final result = _BoxRequest(
      branch: widget.branch,
      worker: widget.worker,
      code: code.text.trim(),
      lot: lot.text.trim(),
      shelf: widget.shelf,
      photos: List.unmodifiable(photos),
    );
    final ok = await _deliverRequest(context, result, share);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, result);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        'Барааны хүсэлт',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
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
                              : (i) => setState(() => photos.removeAt(i)),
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
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: const Text('Зураг сонгох'),
                        ),
                      ],
                      if (busy) const LinearProgressIndicator(),
                      if (error != null)
                        Text(error!, style: const TextStyle(color: errorInk)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: code,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'Нэр эсвэл код (заавал биш)',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: lot,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'Лотын дугаар (заавал биш)',
                ),
              ),
              const SizedBox(height: 18),
              Text(
                canShareBox
                    ? 'Хуваалцах цэснээс хүлээн авагчаа сонгоно уу. Системд автоматаар илгээгдэхгүй.'
                    : 'Хүсэлт болон зургаа нэг JPG файл болгож татаад хариуцсан ажилтанд илгээнэ үү.',
                style: const TextStyle(color: _subtle),
              ),
              const SizedBox(height: 12),
              if (canShareBox)
                FilledButton.icon(
                  onPressed: busy || photos.isEmpty ? null : () => submit(true),
                  icon: const Icon(Icons.send_outlined),
                  label: Text('Хүсэлт илгээх'),
                ),
              OutlinedButton.icon(
                onPressed: busy || photos.isEmpty ? null : () => submit(false),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Хүсэлтийг зургаар татах'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
                        icon: const Icon(Icons.close),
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
                  icon: const Icon(Icons.close, size: 18),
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
