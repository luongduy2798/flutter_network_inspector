# Flutter Network Inspector

Local network inspector for Flutter/Dart apps. It shows Dio, `package:http`,
and wrapped WebSocket traffic in a browser UI on your Mac without proxy or
certificate setup.

## Install

```yaml
dev_dependencies:
  flutter_network_inspector:
    path: packages/flutter_network_inspector
```

```bash
flutter pub get
```

Keep it in `dev_dependencies` and import it only from a debug entrypoint.

## App Setup

Expose a debug interceptor hook in your API client:

```dart
class BaseApi {
  static final List<Interceptor> _extraInterceptors = [];

  static void addInterceptors(Iterable<Interceptor> interceptors) {
    _extraInterceptors.addAll(interceptors);
  }

  static Future<void> init() async {
    dio.interceptors.addAll([
      ..._extraInterceptors,
      // normal interceptors
    ]);
  }
}
```

Move your normal app startup into a reusable function:

```dart
void main() => bootstrapApp();

Future<void> bootstrapApp() async {
  // normal app initialization
  runApp(const MyApp());
}
```

Create `lib/main_debug.dart`:

```dart
// ignore: depend_on_referenced_packages
import 'package:flutter_network_inspector/flutter_network_inspector.dart';

import 'main.dart' as app;
import 'app/utils/api/api.dart';

void main() {
  final config = NetworkInspectorConfig.fromEnvironment();
  if (config.canSend) {
    BaseApi.addInterceptors([
      NetworkInspectorDioInterceptor(config: config),
    ]);
  }

  app.bootstrapApp();
}
```

## Run

Start the collector:

```bash
dart run flutter_network_inspector:server --port 8788
```

Open:

```text
http://localhost:8788
```

Run the app with the debug entrypoint:

```bash
flutter run \
  -t lib/main_debug.dart \
  --dart-define=NETWORK_INSPECTOR_URL=http://localhost:8788
```

For a physical device, use your Mac LAN IP:

```bash
flutter run \
  -t lib/main_debug.dart \
  --dart-define=NETWORK_INSPECTOR_URL=http://192.168.1.10:8788
```

## Optional Makefile

Add this if you want one command to start the collector and run the app:

```makefile
NETWORK_INSPECTOR_PORT ?= auto
NETWORK_INSPECTOR_HOST ?= localhost
NETWORK_INSPECTOR_URL ?=
NETWORK_INSPECTOR_PID_FILE ?= .network_inspector.pid

run-inspector:
	@set -e; \
	PORT="$(NETWORK_INSPECTOR_PORT)"; \
	if [ "$$PORT" = "auto" ]; then \
		PORT=$$(python3 -c 'import socket; s=socket.socket(); s.bind(("", 0)); print(s.getsockname()[1]); s.close()'); \
	fi; \
	URL="$(NETWORK_INSPECTOR_URL)"; \
	if [ -z "$$URL" ]; then URL="http://$(NETWORK_INSPECTOR_HOST):$$PORT"; fi; \
	if lsof -ti tcp:$$PORT >/dev/null; then lsof -ti tcp:$$PORT | xargs -r kill; sleep 1; fi; \
	echo "Starting network inspector on $$URL"; \
	dart run flutter_network_inspector:server --port $$PORT & \
	INSPECTOR_PID=$$!; \
	sleep 1; \
	echo "Open http://localhost:$$PORT"; \
	trap 'kill $$INSPECTOR_PID 2>/dev/null || true; lsof -ti tcp:'"$$PORT"' | xargs -r kill; rm -f $(NETWORK_INSPECTOR_PID_FILE)' EXIT INT TERM; \
	flutter run -t lib/main_debug.dart --dart-define=NETWORK_INSPECTOR_URL=$$URL
```

Use it:

```bash
make run-inspector
```

For a physical device:

```bash
make run-inspector NETWORK_INSPECTOR_HOST=192.168.1.10
```

If the project uses FVM, replace `dart` and `flutter` in the Makefile with
`fvm dart` and `fvm flutter`.

## Other Clients

`package:http`:

```dart
final client = NetworkInspectorHttpClient();
final response = await client.get(Uri.parse('https://example.com'));
```

WebSocket:

```dart
final uri = Uri.parse('wss://example.com/socket');
final raw = WebSocketChannel.connect(uri);
final channel = NetworkInspectorWebSocketChannel(raw, url: uri);
```

## Scope

- Captures only traffic routed through the Dio interceptor, HTTP client, or
  WebSocket wrapper.
- Does not capture native/video/image/Firebase SDK traffic automatically.
- Logs are memory-only and disappear when the collector restarts.
