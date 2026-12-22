import 'dart:js_interop';

@JS('oyudentPC')
external JSPromise<JSString?> _openPC(JSBoolean signedIn);

bool get pcAvailable =>
    const bool.fromEnvironment('WAREHOUSE_PC') &&
    Uri.base.scheme == 'http' &&
    const ['127.0.0.1', 'localhost'].contains(Uri.base.host);
Future<String?> openPC(bool signedIn) async =>
    (await _openPC(signedIn.toJS).toDart)?.toDart;
