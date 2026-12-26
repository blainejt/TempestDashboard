// Tempest Console
// FB Changed (20261212): created this file. It builds the root material app
// from the active theme tokens and shows the dashboard or the setup prompt.

// The SDK marks the material import path; the widgets still build.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// FB Changed (20261215): the app name comes from app_info.dart.
import '../core/app_info.dart';
import '../state/providers.dart';
import '../ui/layout/layout_editor.dart';
// FB Changed (20261220): the app scroll behavior makes dragging scroll on a
// Pi touch screen and leaves the scrollbar drawing to each ScrollArea.
import '../ui/scroll_area.dart';
import '../ui/settings/settings_screen.dart';
import '../ui/shell/dashboard.dart';
import '../ui/theme/theme_spec.dart';

// FB Changed (20261225): the app navigator key lets the startup code open the
// What's new dialog over the dashboard after the first frame.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class TempestApp extends ConsumerWidget {
  const TempestApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(appControllerProvider);
    final theme = controller.theme;
    return MaterialApp(
      // FB Changed (20261225): the app navigator key lets startup show the
      // What's new dialog over the dashboard on the first open.
      navigatorKey: appNavigatorKey,
      // FB Changed (20261215): the app name is Tempest Dashboard now. The old
      // title is kept, commented, for history.
      // title: 'Tempest Console',
      title: appName,
      debugShowCheckedModeBanner: false,
      // FB Changed (20261226): use the public theme builder so golden tests
      // can use the app's real default tile theme. The old line is kept,
      // commented, for history.
      // theme: _materialTheme(theme),
      theme: tempestMaterialTheme(theme),
      // FB Changed (20261220): on Linux a drag scrolls even when a touch
      // screen reports the finger as a mouse. ScrollArea draws its own wide,
      // always visible bar; other scroll views keep the default bar.
      scrollBehavior: const AppScrollBehavior(),
      // FB Changed (20261220): every ScrollArea, including dialogs and the help
      // window, follows the saved scroll bar choice. Off uses the normal
      // dynamic bar. On keeps the wide static bar beside the content.
      builder: (context, child) => ScrollAreaScope(
        alwaysVisible: controller.profile.alwaysShowScrollbar,
        child: child ?? const SizedBox.shrink(),
      ),
      // FB Changed (20261213): old home and builder kept for history. The
      // builder context sits above the Navigator, so the Settings button threw
      // "does not include a Navigator". The scope now sits under the Navigator.
      // home: controller.ready
      //     ? const DashboardScreen()
      //     : const Scaffold(body: Center(child: CircularProgressIndicator())),
      // builder: (context, child) {
      //   return SettingsScope(
      //     openSettings: () => showDialog<void>(
      //       context: context,
      //       builder: (_) => const SettingsScreen(),
      //     ),
      //     child: child ?? const SizedBox.shrink(),
      //   );
      // },
      home: Builder(
        builder: (context) {
          // FB Changed (20261213): the scope now also opens the layout editor.
          return SettingsScope(
            openSettings: () => showDialog<void>(
              context: context,
              builder: (_) => const SettingsScreen(),
            ),
            openLayoutEditor: () => showDialog<void>(
              context: context,
              builder: (_) => const LayoutEditorScreen(),
            ),
            child: controller.ready
                ? const DashboardScreen()
                : const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  ),
          );
        },
      ),
    );
  }

  // FB Changed (20261226): the theme builder is public so golden tests use
  // the app's real default tile theme. The old method line is kept, commented,
  // for history.
  // ThemeData _materialTheme(ThemeSpec? spec) {
  ThemeData tempestMaterialTheme(ThemeSpec? spec) {
    final background = spec?.background ?? const Color(0xFF050B12);
    final accent = spec?.accent ?? const Color(0xFF36C5F0);
    final text = spec?.text ?? const Color(0xFFE6F1FF);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.dark,
        surface: spec?.surface ?? const Color(0xFF0B1826),
      ),
      textTheme: ThemeData.dark().textTheme.apply(bodyColor: text),
      dialogTheme: DialogThemeData(
        backgroundColor: spec?.surface ?? const Color(0xFF0B1826),
      ),
    );
  }
}

class SettingsScope extends InheritedWidget {
  const SettingsScope({
    super.key,
    required this.openSettings,
    required this.openLayoutEditor,
    required super.child,
  });

  final VoidCallback openSettings;
  final VoidCallback openLayoutEditor;

  static SettingsScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>();

  @override
  bool updateShouldNotify(SettingsScope oldWidget) =>
      oldWidget.openSettings != openSettings ||
      oldWidget.openLayoutEditor != openLayoutEditor;
}
