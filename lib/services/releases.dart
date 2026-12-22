import 'dart:convert';

import 'timed_http.dart';

const warehouseRepo = 'Uuganaa0127/Oyudent-Warehouse';
final releasesPage = Uri.https('github.com', '/$warehouseRepo/releases');

/// Tags identify stable releases. The build counter is local package metadata.
class WarehouseVersion implements Comparable<WarehouseVersion> {
  final int major, minor, patch, build;
  const WarehouseVersion(this.major, this.minor, this.patch, this.build);

  static final _number = RegExp(
    r'^v?(0|[1-9]\d{0,4})\.(0|[1-9]\d{0,4})\.(0|[1-9]\d{0,4})(?:\+([1-9]\d{0,4}))?$',
  );

  factory WarehouseVersion.parse(String value) {
    final match = _number.firstMatch(value);
    if (match == null) throw const FormatException();
    final parts = [for (int i = 1; i <= 4; i++) int.parse(match[i] ?? '0')];
    if (parts.any((n) => n > 65535)) throw const FormatException();
    return WarehouseVersion(parts[0], parts[1], parts[2], parts[3]);
  }

  factory WarehouseVersion.fromManifest(String text) {
    final match = RegExp(
      r'^version:[ \t]*([^\s]+)',
      multiLine: true,
    ).firstMatch(text);
    if (match == null) throw const FormatException();
    return WarehouseVersion.parse(match[1]!);
  }

  String get name => '$major.$minor.$patch';
  @override
  int compareTo(WarehouseVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return build.compareTo(other.build);
  }
}

class WarehouseRelease {
  const WarehouseRelease(this.version, this.installer, this.notes);
  final WarehouseVersion version;
  final Uri? installer;
  final String notes;

  bool newerThan(WarehouseVersion current) =>
      version.name == current.name && version.build == 0
      ? false
      : version.compareTo(current) > 0;

  static Future<WarehouseRelease?> latest() async {
    final response = await timedHttp(
      'Шинэчлэлт шалгах',
      const Duration(seconds: 12),
      (client) => client.get(
        Uri.https('api.github.com', '/repos/$warehouseRepo/releases/latest'),
        headers: const {'Accept': 'application/vnd.github+json'},
      ),
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200)
      throw StateError('GitHub HTTP ${response.statusCode}');
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map ||
        data['draft'] == true ||
        data['prerelease'] == true ||
        data['tag_name'] is! String ||
        data['assets'] is! List)
      throw const FormatException();
    final tag = data['tag_name'] as String;
    final version = WarehouseVersion.parse(tag);
    final filename = 'Oyudent-Warehouse-${version.name}-Windows-x64.exe';
    // Never open arbitrary URLs supplied in release notes or asset metadata.
    final expected = Uri.https(
      'github.com',
      '/$warehouseRepo/releases/download/$tag/$filename',
    );
    final available = (data['assets'] as List).whereType<Map>().any(
      (asset) =>
          asset['state'] == 'uploaded' &&
          asset['name'] == filename &&
          asset['browser_download_url'] == expected.toString(),
    );
    final body = data['body'];
    return WarehouseRelease(
      version,
      available ? expected : null,
      body is String ? body.trim() : '',
    );
  }
}
