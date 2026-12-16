# Frontend (`dev_osx_photos`)

Flutter Web client built with [`Forui`](https://forui.dev/) (`FTheme.neutral.light.desktop` / `FTheme.neutral.dark.desktop`) and `MaterialApp` interop.

## Setup & Run

```bash
flutter pub get

# Web (Chrome)
flutter run -d chrome

# Native macOS Desktop (first run adds macos/ runner via `make desktop`)
flutter run -d macos
```

To point at a non-default backend URL:
```bash
flutter run -d chrome --dart-define=API_BASE=http://127.0.0.1:8000
```

## Verification

```bash
flutter analyze
flutter test
```

## Notes for Contributors
- Verify UI changes in **System**, **Light**, and **Dark** themes.
- HTTP transport uses conditional imports (`http_transport_web.dart` via `dart:js_interop` on Web, and `http_transport_io.dart` via `dart:io` on macOS/VM) so both Web and Desktop work without extra dependencies.
