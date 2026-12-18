import 'dart:js_interop';

@JS('localStorage.getItem')
external JSString? _read(JSString key);
@JS('localStorage.setItem')
external void _write(JSString key, JSString data);
@JS('localStorage.removeItem')
external void _remove(JSString key);

String? readCountDraft(String key) => _read(key.toJS)?.toDart;
void saveCountDraft(String key, String? data) {
  if (data == null) {
    _remove(key.toJS);
  } else {
    _write(key.toJS, data.toJS);
  }
}
