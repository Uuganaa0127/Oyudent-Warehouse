import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

bool get hasBoxCamera => false;
bool get canShareBox => false;
Future<List<Uint8List>> pickBoxPhotos(bool camera, int limit) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.image,
    allowMultiple: true,
    withData: true,
  );
  return [
    for (final f in result?.files ?? <PlatformFile>[])
      if (f.bytes != null) f.bytes!,
  ];
}

Future<String> deliverBox(String message, List<Uint8List> photos, bool share) =>
    throw UnsupportedError('Web only');

Future<String?> boxBarcode(List<Uint8List> photos) async => null;
