import 'dart:js_interop';

@JS('window.open')
external void _open(JSString url, JSString target, JSString features);

void openReleaseLink(Uri link) =>
    _open(link.toString().toJS, '_blank'.toJS, 'noopener,noreferrer'.toJS);
