import 'http_transport.dart';

Future<HttpResponseData> sendHttpRequest({
  required String method,
  required String url,
  Map<String, String>? headers,
  String? body,
}) {
  throw UnsupportedError('HTTP transport is only implemented for Flutter Web in this build.');
}
