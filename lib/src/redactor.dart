Map<String, Object?> redactHeaders(
  Map<String, Object?> headers,
  Set<String> redactedHeaders,
) {
  return headers.map((key, value) {
    final normalized = key.toLowerCase();
    if (redactedHeaders.contains(normalized)) {
      return MapEntry(key, '<redacted>');
    }
    return MapEntry(key, value);
  });
}

Object? redactJsonLike(Object? value, Set<String> redactedFields) {
  if (value is Map) {
    return value.map((key, child) {
      final textKey = key.toString();
      final normalized = textKey.toLowerCase();
      final shouldRedact = redactedFields.any(normalized.contains);
      return MapEntry(
        textKey,
        shouldRedact ? '<redacted>' : redactJsonLike(child, redactedFields),
      );
    });
  }
  if (value is List) {
    return value.map((item) => redactJsonLike(item, redactedFields)).toList();
  }
  return value;
}
