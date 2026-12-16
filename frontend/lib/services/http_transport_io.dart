import 'dart:convert';
import 'dart:io';

import 'http_transport.dart';

Future<HttpResponseData> sendHttpRequest({
  required String method,
  required String url,
  Map<String, String>? headers,
  String? body,
}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse(url));
    if (headers != null) {
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });
    }
    if (body != null) {
      final bytes = utf8.encode(body);
      request.contentLength = bytes.length;
      request.add(bytes);
    }

    final response = await request.close();
    final responseBody = await utf8.decodeStream(response);
    return HttpResponseData(statusCode: response.statusCode, body: responseBody);
  } finally {
    client.close(force: false);
  }
}
