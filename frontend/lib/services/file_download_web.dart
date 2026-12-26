import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('document')
external JSObject get _document;

void triggerBrowserDownload(String url, {String? filename}) {
  final anchor = _document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  anchor.setProperty('href'.toJS, url.toJS);
  if (filename != null && filename.isNotEmpty) {
    anchor.setProperty('download'.toJS, filename.toJS);
  }
  anchor.setProperty('rel'.toJS, 'noopener'.toJS);
  final body = _document.getProperty<JSObject>('body'.toJS);
  body.callMethod<JSAny?>('appendChild'.toJS, anchor);
  anchor.callMethod<JSAny?>('click'.toJS);
  body.callMethod<JSAny?>('removeChild'.toJS, anchor);
}
