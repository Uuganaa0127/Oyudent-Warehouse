import 'dart:js_interop';

@JS('oyudentScanCode')
external JSFunction? get _scanner;
@JS('oyudentScanCode')
external JSPromise<JSString?> _scan();

bool get cameraScanAvailable => _scanner != null;
Future<String?> scanCameraCode() async => (await _scan().toDart)?.toDart;

@JS('printShelf')
external bool _printShelf(JSString id, JSString title);
bool printShelf(String id, String title) => _printShelf(id.toJS, title.toJS);
