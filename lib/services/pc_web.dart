import 'dart:js_interop';

@JS('oyudentProductTool')
external JSPromise<JSString?> _productTool(
  JSString branch,
  JSString tool,
  JSString payload,
);
@JS('oyudentCount')
external void openOfflineCount();

bool get pcAvailable =>
    const bool.fromEnvironment('WAREHOUSE_PC') &&
    Uri.base.scheme == 'http' &&
    const ['127.0.0.1', 'localhost'].contains(Uri.base.host);
Future<String?> productTool(String branch, String tool, String payload) async =>
    (await _productTool(branch.toJS, tool.toJS, payload.toJS).toDart)?.toDart;
