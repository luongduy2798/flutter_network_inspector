import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

Map<String, Object?> previewBody(Object? body, int maxBytes) {
  if (body == null) return {'kind': 'empty', 'text': null, 'truncated': false};

  if (body is FormData) {
    return {
      'kind': 'formData',
      'text': 'fields=${body.fields.length}, files=${body.files.length}',
      'truncated': false,
    };
  }

  if (body is Uint8List) {
    return previewBytes(body, maxBytes);
  }
  if (body is List<int>) {
    return previewBytes(Uint8List.fromList(body), maxBytes);
  }

  final text = body is String ? body : _safeJsonEncode(body);
  return previewText(text, maxBytes);
}

Map<String, Object?> previewBytes(Uint8List bytes, int maxBytes) {
  final clipped = bytes.length > maxBytes;
  final visible = clipped ? bytes.sublist(0, maxBytes) : bytes;
  final text = utf8.decode(visible, allowMalformed: true);
  return {
    'kind': 'text',
    'text': text,
    'truncated': clipped,
    'size': bytes.length,
  };
}

Map<String, Object?> previewText(String text, int maxBytes) {
  final bytes = utf8.encode(text);
  return previewBytes(Uint8List.fromList(bytes), maxBytes);
}

String _safeJsonEncode(Object body) {
  try {
    return const JsonEncoder.withIndent('  ').convert(body);
  } catch (_) {
    return body.toString();
  }
}
