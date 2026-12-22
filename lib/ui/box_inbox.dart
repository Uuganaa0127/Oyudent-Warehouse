part of '../main.dart';

class _InboxBell extends StatefulWidget {
  const _InboxBell({
    super.key,
    required this.api,
    required this.branch,
    required this.branches,
    required this.products,
    required this.reload,
  });
  final OyudentApi api;
  final String branch;
  final List<Map<String, dynamic>> branches;
  final Iterable<Product> products;
  final Future<void> Function() reload;
  @override
  State<_InboxBell> createState() => _InboxBellState();
}

class _InboxBellState extends State<_InboxBell> {
  final updates = ValueNotifier<Map<String, dynamic>>({});
  Timer? clock;
  bool polling = false;
  bool inDialog = false;
  @override
  void initState() {
    super.initState();
    refresh();
    clock = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
  }

  @override
  void dispose() {
    clock?.cancel();
    updates.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (polling || !mounted) return;
    polling = true;
    try {
      final result = await widget.api.boxRequests(branch: widget.branch);
      if (!mounted) return;
      final old = {
        for (final r in _asMapList(updates.value['requests']))
          r['id']: r['state'],
      };
      final incoming = _asMapList(result['requests'])
          .where((row) => row['branch']?.toString() == widget.branch)
          .toList();
      updates.value = {...result, 'requests': incoming};
      if (result['admin'] == false) clock?.cancel();
      final count = incoming
          .where(
            (r) =>
                (old[r['id']] == null || old[r['id']] == 'pending') &&
                (r['state'] == 'ready' || r['state'] == 'manual'),
          )
          .length;
      if (count > 0 && !inDialog && ModalRoute.of(context)?.isCurrent == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Бараа бүртгүүлэх $count шинэ хүсэлт ирлээ.'),
            action: SnackBarAction(
              label: 'Нээх',
              onPressed: () {
                if (mounted) open();
              },
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) updates.value = {...updates.value, 'failed': true};
    } finally {
      polling = false;
    }
  }

  Future<void> open() async {
    if (inDialog) return;
    inDialog = true;
    await showDialog<void>(
      context: context,
      builder: (_) => _InboxDialog(
        api: widget.api,
        branch: widget.branch,
        branches: widget.branches,
        products: widget.products,
        updates: updates,
        refresh: refresh,
        reload: widget.reload,
      ),
    );
    inDialog = false;
    if (mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, dynamic>>(
        valueListenable: updates,
        builder: (_, data, child) {
          if (data['admin'] == false) return const SizedBox.shrink();
          final failed = data['failed'] == true;
          final count = _asMapList(data['requests']).length;
          return IconButton(
            tooltip: 'Барааны хүсэлтүүд',
            onPressed: open,
            icon: Badge(
              isLabelVisible: count > 0 || failed,
              label: Text(failed ? '!' : '$count'),
              child: const Icon(Icons.notifications_outlined),
            ),
          );
        },
      );
}

class _InboxDialog extends StatefulWidget {
  const _InboxDialog({
    required this.api,
    required this.branch,
    required this.branches,
    required this.products,
    required this.updates,
    required this.refresh,
    required this.reload,
  });
  final OyudentApi api;
  final String branch;
  final List<Map<String, dynamic>> branches;
  final Iterable<Product> products;
  final ValueNotifier<Map<String, dynamic>> updates;
  final Future<void> Function() refresh, reload;
  @override
  State<_InboxDialog> createState() => _InboxDialogState();
}

class _InboxDialogState extends State<_InboxDialog> {
  bool busy = false;
  String? error;
  final keyInput = TextEditingController();
  @override
  void dispose() {
    keyInput.dispose();
    super.dispose();
  }

  String branchName(String id) {
    final b = widget.branches
        .where((b) => b['id'].toString() == id)
        .firstOrNull;
    return (b?['name'] ?? b?['branch_name'] ?? id).toString();
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } catch (_) {
      if (mounted)
        setState(
          () => error = 'Хүсэлтийг боловсруулж чадсангүй. Төлөв болон холболтоо шалгана уу.',
        );
    } finally {
      if (mounted) {
        await widget.refresh();
        if (mounted) setState(() => busy = false);
      }
    }
  }

  Future<void> action(Map row, String command) async {
    if (command != 'retry') {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            command == 'release' ? 'Дахин нээх үү?' : 'Хүсэлтийг хаах уу?',
          ),
          content: Text(
            command == 'release'
                ? 'Бараа бүртгэгдээгүй эсэхийг эхлээд шалгана уу.'
                : 'Хүсэлт жагсаалтаас арилна. Барааны бүртгэл өөрчлөгдөхгүй.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Болих'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Тийм'),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    await widget.api.boxRequests(
      branch: widget.branch,
      id: row['id'],
      payload: {'action': command},
    );
  }

  Future<void> review(int id) async {
    final row = await widget.api.boxRequests(branch: widget.branch, id: id);
    if (!mounted || !['ready', 'manual'].contains(row['state'])) return;
    if (row['branch']?.toString() != widget.branch || row['id'] != id) {
      throw const FormatException('Хүсэлтийн салбар зөрүүтэй байна.');
    }
    final fields = <BoxField, String>{
      for (final f in BoxField.values)
        if (f.clean(row['fields'][f.name]) case final String v) f: v,
    };
    final photos = [
      for (final pic in row['photos'] as List) base64Decode(pic as String),
    ];
    final request = _BoxRequest(
      branch: branchName(row['branch']),
      worker: row['worker'],
      code: row['code'],
      shelf: row['shelf'],
      photos: photos,
      fields: fields,
    );
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProductCreateDialog(
        branch: widget.branch,
        branches: widget.branches,
        apiToken: widget.api.token,
        inboxRequest: request,
        requestId: id,
        boxProducts: widget.products,
      ),
    );
    if (saved == true && mounted) {
      Navigator.of(context).pop();
      await widget.reload();
    }
  }

  Widget item(Map<String, dynamic> row, bool ai) {
    final state = row['state'];
    final fields = row['fields'];
    final pending = state == 'pending', claimed = state == 'registering';
    final status = switch (state) {
      'pending' => 'Шошго уншиж байна…',
      'ready' => 'Маягт бэлэн',
      'registering' => 'Бүртгэж байна',
      _ => 'Зураг, мэдээллийг шалгана уу',
    };
    return Card(
      shape: _panelShape,
      child: Column(
        children: [
          ListTile(
            onTap: busy || pending || claimed
                ? null
                : () => run(() => review(row['id'])),
            title: Text(
              fields['name'] ??
                  fields['reference'] ??
                  fields['barcode'] ??
                  'Хүсэлт #${row["id"]}',
            ),
            subtitle: Text(
              '${branchName(row["branch"])} · ${row["worker"]}\n$status',
            ),
            trailing: pending
                ? const Icon(Icons.hourglass_top)
                : const Icon(Icons.chevron_right),
          ),
          Wrap(
            children: [
              if (state == 'manual' && ai)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() => action(row, 'retry')),
                  child: const Text('AI-аар унших'),
                ),
              if (!claimed && !pending)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() => action(row, 'dismiss')),
                  child: const Text('Бүртгэлтэй · хаах'),
                ),
              if (claimed && row['canResolve'] == true) ...[
                TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() => action(row, 'complete')),
                  child: const Text('Хадгалсан · хаах'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => run(() => action(row, 'release')),
                  child: const Text('Дахин нээх'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    title: const Text('Барааны хүсэлтүүд'),
    content: SizedBox(
      width: 560,
      child: ValueListenableBuilder<Map<String, dynamic>>(
        valueListenable: widget.updates,
        builder: (_, data, child) {
          final rows = _asMapList(data['requests']);
          final ai = data['configured'] == true;
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy && ModalRoute.of(context)?.isCurrent == true)
                  const LinearProgressIndicator(),
                if (data['failed'] == true)
                  const Text(
                    'Хүсэлтийн сервертэй холбогдож чадсангүй.',
                    style: TextStyle(color: errorInk),
                  ),
                if (error != null)
                  Text(error!, style: const TextStyle(color: errorInk)),
                if (data['admin'] == true && data['managed'] != true)
                  ExpansionTile(
                    title: Text(
                      ai ? 'AI түлхүүр солих' : 'AI танилтыг идэвхжүүлэх',
                    ),
                    children: [
                      const Text(
                        'Сервер дахин асах хүртэл түлхүүрийг санах ойд хадгална. Шинэ хүсэлтийн зургийг Kimi рүү автоматаар илгээнэ.',
                      ),
                      TextField(
                        controller: keyInput,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Kimi API түлхүүр',
                        ),
                      ),
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                await widget.api.boxRequests(
                                  payload: {
                                    'action': 'configure',
                                    'key': keyInput.text.trim(),
                                  },
                                );
                                if (mounted) keyInput.clear();
                              }),
                        child: const Text('Идэвхжүүлэх'),
                      ),
                    ],
                  ),
                if (rows.isEmpty && data['admin'] == true)
                  const Text('Шийдээгүй хүсэлт алга.'),
                for (final row in rows) item(row, ai),
              ],
            ),
          );
        },
      ),
    ),
    actions: [
      IconButton(
        onPressed: busy ? null : widget.refresh,
        icon: const Icon(Icons.refresh),
        tooltip: 'Шинэчлэх',
      ),
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Хаах'),
      ),
    ],
  );
}
