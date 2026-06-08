import 'package:dio/dio.dart';

import 'body_preview.dart';
import 'client.dart';
import 'config.dart';
import 'redactor.dart';

class NetworkInspectorDioInterceptor extends Interceptor {
  NetworkInspectorDioInterceptor({
    NetworkInspectorConfig? config,
    NetworkInspectorClient? client,
  }) : this._(config ?? NetworkInspectorConfig.fromEnvironment(), client);

  NetworkInspectorDioInterceptor._(this.config, NetworkInspectorClient? client)
    : _client = client ?? NetworkInspectorClient(config);

  static const _idKey = 'network_inspector_id';
  static const _startedAtKey = 'network_inspector_started_at';

  final NetworkInspectorConfig config;
  final NetworkInspectorClient _client;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!config.canSend) return handler.next(options);

    final id =
        'dio-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(options)}';
    options.extra[_idKey] = id;
    options.extra[_startedAtKey] = DateTime.now().microsecondsSinceEpoch;

    _client.send({
      'type': 'request',
      'id': id,
      'timestamp': DateTime.now().toIso8601String(),
      'protocol': 'http',
      'source': 'dio',
      'method': options.method,
      'url': options.uri.toString(),
      'query': Map<String, Object?>.from(options.queryParameters),
      'headers': redactHeaders(
        options.headers.map((key, value) => MapEntry(key, value)),
        config.redactedHeaders,
      ),
      'contentType': options.contentType,
      'body': previewBody(
        redactJsonLike(options.data, config.redactedJsonFields),
        config.maxBodyBytes,
      ),
    });

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (config.canSend) {
      final options = response.requestOptions;
      _client.send({
        'type': 'response',
        'id': options.extra[_idKey]?.toString(),
        'timestamp': DateTime.now().toIso8601String(),
        'status': response.statusCode,
        'statusMessage': response.statusMessage,
        'headers': redactHeaders(
          response.headers.map.map(
            (key, value) => MapEntry(key, value.join(', ')),
          ),
          config.redactedHeaders,
        ),
        'durationMs': _durationMs(options),
        'size': _estimateSize(response.data),
        'body': previewBody(
          redactJsonLike(response.data, config.redactedJsonFields),
          config.maxBodyBytes,
        ),
      });
    }

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (config.canSend) {
      final options = err.requestOptions;
      _client.send({
        'type': 'error',
        'id': options.extra[_idKey]?.toString(),
        'timestamp': DateTime.now().toIso8601String(),
        'status': err.response?.statusCode,
        'errorType': err.type.name,
        'error': err.error?.toString() ?? err.message,
        'durationMs': _durationMs(options),
        'body': previewBody(
          redactJsonLike(err.response?.data, config.redactedJsonFields),
          config.maxBodyBytes,
        ),
      });
    }

    handler.next(err);
  }

  int? _durationMs(RequestOptions options) {
    final startedAt = options.extra[_startedAtKey];
    if (startedAt is! int) return null;
    final elapsedMicros = DateTime.now().microsecondsSinceEpoch - startedAt;
    return (elapsedMicros / 1000).round();
  }

  int? _estimateSize(Object? data) {
    final preview = previewBody(data, config.maxBodyBytes);
    final size = preview['size'];
    return size is int ? size : null;
  }
}
