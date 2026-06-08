class NetworkInspectorConfig {
  const NetworkInspectorConfig({
    required this.collectorUrl,
    this.maxBodyBytes = 128 * 1024,
    this.redactedHeaders = defaultRedactedHeaders,
    this.redactedJsonFields = defaultRedactedJsonFields,
    this.enabled = true,
  });

  factory NetworkInspectorConfig.fromEnvironment() {
    const value = String.fromEnvironment('NETWORK_INSPECTOR_URL');
    return NetworkInspectorConfig(
      collectorUrl: value,
      enabled: value.isNotEmpty,
    );
  }

  static const Set<String> defaultRedactedHeaders = {
    'authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
  };

  static const Set<String> defaultRedactedJsonFields = {
    'token',
    'password',
    'secret',
    'credential',
  };

  final String collectorUrl;
  final int maxBodyBytes;
  final Set<String> redactedHeaders;
  final Set<String> redactedJsonFields;
  final bool enabled;

  bool get canSend => enabled && collectorUrl.trim().isNotEmpty;

  Uri endpoint(String path) {
    final base = collectorUrl.endsWith('/')
        ? collectorUrl.substring(0, collectorUrl.length - 1)
        : collectorUrl;
    return Uri.parse('$base$path');
  }
}
