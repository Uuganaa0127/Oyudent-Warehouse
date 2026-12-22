part of '../main.dart';

enum CountAccess {
  none,
  read,
  decide;

  static CountAccess fromUser(Map<String, dynamic> user) {
    final roles = user['roles'], perms = user['perms'];
    if ((roles is List && roles.contains('SUPER_ADMIN')) ||
        user['roleCode'] == 'SUPER_ADMIN')
      return decide;
    if (perms is! List || !perms.contains('GET_API_V1_WAREHOUSE_COUNTS_REVIEW'))
      return none;
    return perms.contains('POST_API_V1_WAREHOUSE_COUNTS_DECISION')
        ? decide
        : read;
  }
}

const _countStates = {
  'pending': 'Хүлээгдэж буй',
  'approved': 'Баталсан',
  'rejected': 'Буцаасан',
};
const _reviewPath = '/warehouse/counts/review';
String _reviewDate(dynamic v) =>
    DateTime.tryParse('$v')?.toLocal().toString().substring(0, 16) ?? '';
String _reviewError(Object e) => e.toString().replaceFirst('Exception: ', '');

String _countLineTitle(_Row r) {
  final expiry = _lotExpiry(r);
  final invoice = _invoiceNumber(r);
  return _joinFields([
    r['product'],
    r['detail'],
    if (invoice.isNotEmpty) 'Нэхэмжлэх № $invoice',
    if (expiry.isNotEmpty) _expiryCaption(expiry),
  ]);
}

class _CountReview extends StatefulWidget {
  const _CountReview({
    required this.api,
    required this.branch,
    required this.branchName,
    required this.refs,
    required this.canDecide,
    required this.onChanged,
  });
  final OyudentApi api;
  final String branch, branchName;
  final List<_Row> refs;
  final bool canDecide;
  final VoidCallback onChanged;

  bool includes(_Row row) => _matchesBranch(row, branch, refs: refs);

  Future<List<_Row>> fetch({String? id}) async {
    final uri = Uri(
      path: _reviewPath,
      queryParameters: {'branch_id': branch, if (id != null) 'id': id},
    );
    final data = _asMapList(await api.get(uri.toString()));
    if (id == null) return data.where(includes).toList();
    // Detail rows can inherit the branch of their verified report.
    if (data.any(
      (r) =>
          !_matchesBranch(r, branch, refs: refs, allowUnscoped: true) ||
          (r['report_id'] != null && r['report_id'].toString() != id),
    )) {
      throw Exception('Тайлангийн салбар эсвэл дугаар зөрж байна.');
    }
    return data;
  }

  @override
  State<_CountReview> createState() => _CountReviewState();
}

class _CountReviewState extends State<_CountReview> {
  String status = 'pending', query = '';
  late Future<List<_Row>> reports = widget.fetch();
  void reload() => setState(() {
    reports = widget.fetch();
  });
  Future<void> open(_Row report) async {
    if (!widget.includes(report) || report['id'] == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _ReviewLines(parent: widget, report: report),
      ),
    );
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Тооллого хянах'),
      actions: [
        IconButton(
          tooltip: 'Шинэчлэх',
          onPressed: reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    labelText: '${widget.branchName} · Дугаар, ажилтан',
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (s) =>
                      setState(() => query = s.trim().toLowerCase()),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final e in _countStates.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: status == e.key,
                        onSelected: (_) => setState(() => status = e.key),
                      ),
                  ],
                ),
                Expanded(
                  child: FutureBuilder<List<_Row>>(
                    future: reports,
                    builder: (_, snap) {
                      if (snap.connectionState != ConnectionState.done)
                        return const Center(child: CircularProgressIndicator());
                      if (snap.hasError)
                        return Center(child: Text(_reviewError(snap.error!)));
                      final rows = snap.data!
                          .where(
                            (r) =>
                                r['status'] == status &&
                                [
                                  r['id'],
                                  widget.branchName,
                                  r['author'],
                                  r['reviewer'],
                                ].join(' ').toLowerCase().contains(query),
                          )
                          .toList();
                      if (rows.isEmpty)
                        return const Center(child: Text('Тайлан олдсонгүй.'));
                      return ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, i) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          return ListTile(
                            title: Text(
                              "#${r['id']} · ${widget.branchName} · ${r['n']} мөр",
                            ),
                            subtitle: Text(
                              "${r['author']} · ${_reviewDate(r['saved'])}",
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => open(r),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ReviewLines extends StatefulWidget {
  const _ReviewLines({required this.parent, required this.report});
  final _CountReview parent;
  final _Row report;
  @override
  State<_ReviewLines> createState() => _ReviewLinesState();
}

class _ReviewLinesState extends State<_ReviewLines> {
  bool saving = false, changedOnly = false;
  String error = '';
  _Row get report => widget.report;
  late final lines = widget.parent.fetch(id: '${report['id']}');
  num delta(_Row r) => num.parse("${r['delta']}");
  Future<void> decide(bool approve, String summary) async {
    if (saving || !widget.parent.includes(report)) return;
    String note = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          scrollable: true,
          title: Text("Тайлан #${report['id']} · ${widget.parent.branchName}"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                approve ? '$summary\nБаталмагц үлдэгдэл өөрчлөгдөнө.' : 'Үлдэгдэл өөрчлөгдөхгүй. Ажилтан буцаасан шалтгааныг харна.',
              ),
              const SizedBox(height: 14),
              TextField(
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: approve ? 'Тайлбар' : 'Буцаах шалтгаан',
                ),
                onChanged: (s) => refresh(() => note = s.trim()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Цуцлах'),
            ),
            FilledButton(
              onPressed: approve || note.isNotEmpty
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('Шийдвэр хадгалах'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      saving = true;
      error = '';
    });
    try {
      final result = await widget.parent.api.post(
        '/warehouse/counts/decision?branch_id=${Uri.encodeQueryComponent(widget.parent.branch)}',
        {
          'id': report['id'],
          'action': approve ? 'approved' : 'rejected',
          'reason': note,
        },
      );
      if (result['data'] != true)
        throw const FormatException('Тайлангийн төлөвийг дахин шалгана уу.');
      if (approve) widget.parent.onChanged();
      if (!mounted) return;
      setState(() => saving = false);
      _notice(context, approve ? 'Тооллого батлагдлаа.' : 'Тайланг буцаалаа.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(() {
          saving = false;
          error = _reviewError(e);
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text("#${report['id']} · ${widget.parent.branchName}"),
      ),
      body: SafeArea(
        child: FutureBuilder<List<_Row>>(
          future: lines,
          builder: (_, snap) {
            if (snap.hasError)
              return Center(child: Text(_reviewError(snap.error!)));
            if (!snap.hasData)
              return const Center(child: CircularProgressIndicator());
            final all = snap.data!;
            if (all.isEmpty || all.length != report['n'])
              return const Center(
                child: Text(
                  'Мөрийн мэдээлэл дутуу байна. Тайланг дахин нээнэ үү.',
                ),
              );
            final changes = all.where((r) => delta(r) != 0).toList();
            final rows = changedOnly ? changes : all;
            final plus = changes.fold<num>(
              0,
              (s, r) => s + math.max(0, delta(r)),
            );
            final minus = changes.fold<num>(
              0,
              (s, r) => s + math.max(0, -delta(r)),
            );
            final summary =
                '${changes.length} мөрийн зөрүү · Нэмэх ${_stockText(plus)} · Хасах ${_stockText(minus)}';
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                        itemCount: rows.length + 1,
                        itemBuilder: (_, i) {
                          if (i == 0)
                            return Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "${_countStates[report['status']]} · ${report['author']} · ${_reviewDate(report['saved'])}",
                                  ),
                                  if (report['reviewed_at'] != null)
                                    Text(
                                      "${report['reviewer']} · ${_reviewDate(report['reviewed_at'])} · ${report['reason'] ?? ''}",
                                    ),
                                  const SizedBox(height: 12),
                                  Text(
                                    summary,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  FilterChip(
                                    label: const Text('Зөвхөн зөрүүтэй мөр'),
                                    selected: changedOnly,
                                    onSelected: (v) =>
                                        setState(() => changedOnly = v),
                                  ),
                                ],
                              ),
                            );
                          final r = rows[i - 1];
                          final d = delta(r);
                          return Card(
                            child: ListTile(
                              title: Text(_countLineTitle(r)),
                              subtitle: Text(
                                "Систем ${r['expected']} · Тоолсон ${r['counted']} · Зөрүү ${d > 0 ? '+' : ''}${_stockText(d)}\nЛотын үлдэгдэл ${r['balance']} → ${_stockText(num.parse('${r['balance']}') + d)} · ${_reviewDate(r['at'])}",
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    if (error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (saving) const LinearProgressIndicator(),
                    if (widget.parent.canDecide &&
                        report['status'] == 'pending')
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton(
                              onPressed: saving
                                  ? null
                                  : () => decide(false, summary),
                              child: const Text('Буцаах'),
                            ),
                            const SizedBox(width: 12),
                            FilledButton(
                              onPressed: saving || error.isNotEmpty
                                  ? null
                                  : () => decide(true, summary),
                              child: const Text('Батлах'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
