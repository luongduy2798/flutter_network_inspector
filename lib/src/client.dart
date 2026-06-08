import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

class NetworkInspectorClient {
  NetworkInspectorClient(this.config, {http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final NetworkInspectorConfig config;
  final http.Client _httpClient;

  void send(Map<String, Object?> event) {
    if (!config.canSend) return;
    unawaited(_send(event));
  }

  Future<void> flush(Map<String, Object?> event) => _send(event);

  Future<void> _send(Map<String, Object?> event) async {
    if (!config.canSend) return;
    try {
      await _httpClient.post(
        config.endpoint('/api/events'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode(event),
      );
    } catch (_) {
      // The inspector must never affect app networking.
    }
  }

  void close() {
    _httpClient.close();
  }
}
