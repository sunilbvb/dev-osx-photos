import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'http_transport.dart';

Future<HttpResponseData> sendHttpRequest({
  required String method,
  required String url,
  Map<String, String>? headers,
  String? body,
}) async {
  final init = JSObject()..setProperty('method'.toJS, method.toJS);

  if (headers != null && headers.isNotEmpty) {
    final jsHeaders = JSObject();
    for (final entry in headers.entries) {
      jsHeaders.setProperty(entry.key.toJS, entry.value.toJS);
    }
    init.setProperty('headers'.toJS, jsHeaders);
  }

  if (body != null) {
    init.setProperty('body'.toJS, body.toJS);
  }

  final fetchPromise = globalContext.callMethod<JSPromise<JSObject>>('fetch'.toJS, url.toJS, init);
  final response = await fetchPromise.toDart;
  final status = (response.getProperty<JSNumber>('status'.toJS)).toDartInt;
  final textPromise = response.callMethod<JSPromise<JSString>>('text'.toJS);
  final responseText = (await textPromise.toDart).toDart;

  return HttpResponseData(statusCode: status, body: responseText);
}
