export 'http_transport_stub.dart'
    if (dart.library.js_interop) 'http_transport_web.dart'
    if (dart.library.io) 'http_transport_io.dart';

class HttpResponseData {
  final int statusCode;
  final String body;

  const HttpResponseData({required this.statusCode, required this.body});
}
