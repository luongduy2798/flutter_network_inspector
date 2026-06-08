import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'body_preview.dart';
import 'client.dart';
import 'config.dart';
import 'redactor.dart';

class NetworkInspectorHttpClient extends http.BaseClient {
  NetworkInspectorHttpClient({
    http.Client? inner,
    NetworkInspectorConfig? config,
    NetworkInspectorClient? client,
  }) : this._(
         inner ?? http.Client(),
         config ?? NetworkInspectorConfig.fromEnvironment(),
         client,
       );

  NetworkInspectorHttpClient._(
    this._inner,
    this.config,
    NetworkInspectorClient? client,
  ) : _client = client ?? NetworkInspectorClient(config);

  final http.Client _inner;
  final NetworkInspectorConfig config;
  final NetworkInspectorClient _client;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!config.canSend) return _inner.send(request);

    final id =
        'http-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(request)}';
    final startedAt = DateTime.now();

    _client.send({
      'type': 'request',
      'id': id,
      'timestamp': startedAt.toIso8601String(),
      'protocol': 'http',
      'source': 'http',
      'method': request.method,
      'url': request.url.toString(),
      'query': request.url.queryParameters,
      'headers': redactHeaders(
        request.headers.map((key, value) => MapEntry(key, value)),
        config.redactedHeaders,
      ),
      'contentType': request.headers['content-type'],
      'body': _requestBodyPreview(request),
    });

    try {
      final response = await _inner.send(request);
      final bytes = await response.stream.toBytes();
      final duration = DateTime.now().difference(startedAt).inMilliseconds;

      _client.send({
        'type': 'response',
        'id': id,
        'timestamp': DateTime.now().toIso8601String(),
        'status': response.statusCode,
        'statusMessage': response.reasonPhrase,
        'headers': redactHeaders(
          response.headers.map((key, value) => MapEntry(key, value)),
          config.redactedHeaders,
        ),
        'durationMs': duration,
        'size': bytes.length,
        'body': previewBytes(Uint8List.fromList(bytes), config.maxBodyBytes),
      });

      return http.StreamedResponse(
        Stream.value(bytes),
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (error) {
      _client.send({
        'type': 'error',
        'id': id,
        'timestamp': DateTime.now().toIso8601String(),
        'errorType': error.runtimeType.toString(),
        'error': error.toString(),
        'durationMs': DateTime.now().difference(startedAt).inMilliseconds,
      });
      rethrow;
    }
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }

  Map<String, Object?> _requestBodyPreview(http.BaseRequest request) {
    if (request is http.Request) {
      return previewBytes(
        Uint8List.fromList(request.bodyBytes),
        config.maxBodyBytes,
      );
    }
    if (request is http.MultipartRequest) {
      return {
        'kind': 'multipart',
        'text':
            'fields=${request.fields.length}, files=${request.files.length}',
        'truncated': false,
      };
    }
    return previewText(
      '<streamed request body>',
      utf8.encode('<streamed request body>').length,
    );
  }
}
