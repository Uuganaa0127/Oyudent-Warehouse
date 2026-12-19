import 'dart:typed_data';
import 'dart:js_interop';

@JS('oyudentBoxPhotos')
external JSPromise<JSArray<JSUint8Array>> _pick(
  JSBoolean camera,
  JSNumber limit,
);
@JS('oyudentBoxSend')
external JSPromise<JSString> _deliver(
  JSString message,
  JSArray<JSUint8Array> photos,
  JSBoolean share,
);
@JS('oyudentBoxCamera')
external JSBoolean get _camera;
@JS('oyudentBoxCanShare')
external JSBoolean get _sharing;

bool get hasBoxCamera => _camera.toDart;
bool get canShareBox => _sharing.toDart;
Future<List<Uint8List>> pickBoxPhotos(bool camera, int limit) async {
  final images = await _pick(camera.toJS, limit.toJS).toDart;
  return [for (final bytes in images.toDart) bytes.toDart];
}

Future<String> deliverBox(
  String message,
  List<Uint8List> photos,
  bool share,
) async => (await _deliver(
  message.toJS,
  photos.map((p) => p.toJS).toList().toJS,
  share.toJS,
).toDart).toDart;

@JS('oyudentBoxBarcode')
external JSPromise<JSString> _boxBarcode(JSArray<JSUint8Array> photos);
Future<String?> boxBarcode(List<Uint8List> photos) async {
  final code = (await _boxBarcode(
    photos.map((p) => p.toJS).toList().toJS,
  ).toDart).toDart;
  return code.isEmpty ? null : code;
}
