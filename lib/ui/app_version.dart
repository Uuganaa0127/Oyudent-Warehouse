part of '../main.dart';

final _updates = _UpdateState();

class _UpdateState extends ChangeNotifier {
  final installed = rootBundle
      .loadString('pubspec.yaml')
      .then(WarehouseVersion.fromManifest);
  WarehouseRelease? release;
  bool checking = false, checked = false, failed = false;

  void checkOnce() {
    if (!checked && !checking) check();
  }

  Future<void> check() async {
    if (checking) return;
    checking = true;
    failed = false;
    notifyListeners();
    try {
      release = await WarehouseRelease.latest();
    } catch (_) {
      failed = true;
      release = null;
    } finally {
      checking = false;
      checked = true;
      notifyListeners();
    }
  }
}

class _VersionButton extends StatelessWidget {
  const _VersionButton();

  @override
  Widget build(BuildContext context) => FutureBuilder<WarehouseVersion>(
    future: _updates.installed,
    builder: (context, snapshot) {
      final current = snapshot.data;
      if (current == null)
        return snapshot.hasError
            ? const Text(
                'Хувилбарын мэдээлэл олдсонгүй.',
                style: TextStyle(color: muted),
              )
            : const SizedBox(height: 44);
      return ListenableBuilder(
        listenable: _updates,
        builder: (context, child) {
          final available = _updates.release?.newerThan(current) ?? false;
          return TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: available ? green : muted,
              textStyle: const TextStyle(fontSize: 12),
            ),
            onPressed: () {
              _updates.check();
              showDialog<void>(
                context: context,
                builder: (_) => _VersionDialog(current: current),
              );
            },
            icon: Icon(
              available
                  ? Icons.new_releases_outlined
                  : Icons.system_update_alt_rounded,
              size: 16,
            ),
            label: Text(
              'v${current.name} · ${available ? "Шинэ хувилбар" : "Шинэчлэлт шалгах"}',
              textAlign: TextAlign.center,
            ),
          );
        },
      );
    },
  );
}

class _VersionDialog extends StatelessWidget {
  const _VersionDialog({required this.current});
  final WarehouseVersion current;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _updates,
    builder: (context, child) {
      final latest = _updates.release;
      final newer = latest?.newerThan(current) ?? false;
      final file = newer && !_updates.checking ? latest?.installer : null;
      final status = _updates.checking
          ? 'GitHub дээр шинэчлэлт шалгаж байна…'
          : _updates.failed
          ? 'Шинэчлэлт шалгаж чадсангүй. Холболтоо шалгаад дахин оролдоно уу.'
          : latest == null
          ? 'GitHub дээр нийтэлсэн хувилбар одоогоор алга.'
          : !newer
          ? 'Шинэчлэлт шаардлагагүй.'
          : file == null
          ? 'v${latest.version.name} гарсан. Windows файл хараахан нийтлэгдээгүй байна.'
          : 'v${latest.version.name} татахад бэлэн.';
      return AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        title: const Text('Oyudent Warehouse'),
        scrollable: true,
        content: SizedBox(
          width: 405,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Одоогийн хувилбар  v${current.name}  ·  Build ${current.build}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              if (_updates.checking) const LinearProgressIndicator(),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _updates.failed ? warningSurface : activeSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  status,
                  style: TextStyle(color: _updates.failed ? warningInk : ink),
                ),
              ),
              if (!_updates.checking &&
                  latest != null &&
                  newer &&
                  latest.notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Өөрчлөлтүүд',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  latest.notes,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (file != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => openReleaseLink(file),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Windows x64 татах'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ажлаа хадгалаад “Stop and exit” дарж хуучин хувилбарыг хаана уу. Дараа нь татсан EXE файлаа нээнэ үү.',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ],
              TextButton.icon(
                onPressed: () => openReleaseLink(releasesPage),
                icon: const Icon(Icons.history, size: 18),
                label: const Text('Хувилбарын түүх'),
              ),
            ],
          ),
        ),
        actions: [
          if (!_updates.checking && _updates.failed)
            TextButton(
              onPressed: _updates.check,
              child: const Text('Дахин шалгах'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Хаах'),
          ),
        ],
      );
    },
  );
}
