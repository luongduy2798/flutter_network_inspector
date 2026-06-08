import 'dart:async';

import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'body_preview.dart';
import 'client.dart';
import 'config.dart';

class NetworkInspectorWebSocketChannel
    with StreamChannelMixin
    implements WebSocketChannel {
  NetworkInspectorWebSocketChannel(
    WebSocketChannel inner, {
    required Uri url,
    NetworkInspectorConfig? config,
    NetworkInspectorClient? client,
  }) : this._(
         inner,
         url,
         config ?? NetworkInspectorConfig.fromEnvironment(),
         client,
       );

  NetworkInspectorWebSocketChannel._(
    this._inner,
    Uri url,
    this.config,
    NetworkInspectorClient? client,
  ) : id =
          'ws-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(_inner)}',
      _client = client ?? NetworkInspectorClient(config) {
    if (config.canSend) {
      _client.send({
        'type': 'websocket',
        'id': id,
        'timestamp': DateTime.now().toIso8601String(),
        'event': 'connect',
        'url': url.toString(),
      });
    }

    stream = _inner.stream.map((event) {
      _sendFrame('in', event);
      return event;
    });
    sink = _InspectorWebSocketSink(_inner.sink, this);
  }

  final WebSocketChannel _inner;
  final NetworkInspectorConfig config;
  final NetworkInspectorClient _client;
  final String id;

  @override
  late final Stream stream;

  @override
  late final WebSocketSink sink;

  @override
  int? get closeCode => _inner.closeCode;

  @override
  String? get closeReason => _inner.closeReason;

  @override
  String? get protocol => _inner.protocol;

  @override
  Future<void> get ready => _inner.ready;

  void _sendFrame(String direction, Object? payload) {
    if (!config.canSend) return;
    _client.send({
      'type': 'websocket',
      'id': id,
      'timestamp': DateTime.now().toIso8601String(),
      'event': 'frame',
      'direction': direction,
      'body': previewBody(payload, config.maxBodyBytes),
    });
  }

  void _sendClose(int? closeCode, String? closeReason) {
    if (!config.canSend) return;
    _client.send({
      'type': 'websocket',
      'id': id,
      'timestamp': DateTime.now().toIso8601String(),
      'event': 'close',
      'closeCode': closeCode,
      'closeReason': closeReason,
    });
  }
}

class _InspectorWebSocketSink implements WebSocketSink {
  _InspectorWebSocketSink(this._inner, this._channel);

  final WebSocketSink _inner;
  final NetworkInspectorWebSocketChannel _channel;

  @override
  Future get done => _inner.done;

  @override
  void add(Object? event) {
    _channel._sendFrame('out', event);
    _inner.add(event);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    _inner.addError(error, stackTrace);
  }

  @override
  Future addStream(Stream stream) => _inner.addStream(
    stream.map((event) {
      _channel._sendFrame('out', event);
      return event;
    }),
  );

  @override
  Future close([int? closeCode, String? closeReason]) {
    _channel._sendClose(closeCode, closeReason);
    return _inner.close(closeCode, closeReason);
  }
}
