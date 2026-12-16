import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/dashboard_page.dart';
import 'services/api_client.dart';

void main() {
  runApp(const DevOsxPhotosApp());
}

class DevOsxPhotosApp extends StatefulWidget {
  final PhotosApiClient? apiClient;

  const DevOsxPhotosApp({this.apiClient, super.key});

  @override
  State<DevOsxPhotosApp> createState() => _DevOsxPhotosAppState();
}

class _DevOsxPhotosAppState extends State<DevOsxPhotosApp> {
  ThemeMode _themeMode = .system;

  void _cycleThemeMode() {
    setState(() {
      _themeMode = switch (_themeMode) {
        ThemeMode.system => ThemeMode.light,
        ThemeMode.light => ThemeMode.dark,
        ThemeMode.dark => ThemeMode.system,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final lightTheme = FTheme.neutral.light.desktop;
    final darkTheme = FTheme.neutral.dark.desktop;

    return MaterialApp(
      title: 'dev-osx-photos',
      debugShowCheckedModeBanner: false,
      theme: lightTheme.toApproximateMaterialTheme(),
      darkTheme: darkTheme.toApproximateMaterialTheme(),
      themeMode: _themeMode,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return FTheme(
          data: isDark ? darkTheme : lightTheme,
          child: FToaster(child: child ?? const SizedBox.shrink()),
        );
      },
      home: DashboardPage(
        themeMode: _themeMode,
        onCycleTheme: _cycleThemeMode,
        apiClient: widget.apiClient,
      ),
    );
  }
}
