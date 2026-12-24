import 'package:material_ui/material_ui.dart';

import 'screens/splash_screen.dart';
import 'settings.dart';
import 'shell.dart';
import 'store.dart';
import 'theme.dart';
import 'vulnemobil.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  final store = await SavedStore.open();
  VulneMobil.instance.start();
  runApp(AnyAnyApp(settings: settings, store: store));
}

class AnyAnyApp extends StatefulWidget {
  const AnyAnyApp({
    super.key,
    required this.settings,
    required this.store,
    this.showSplash = true,
  });

  final AppSettings settings;
  final SavedStore store;
  final bool showSplash;

  @override
  State<AnyAnyApp> createState() => _AnyAnyAppState();
}

class _AnyAnyAppState extends State<AnyAnyApp> {
  late bool _splash = widget.showSplash;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.settings,
      builder: (context, _) => MaterialApp(
        title: 'AnyAny',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: widget.settings.themeMode,
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 600),
          switchInCurve: Curves.easeOut,
          child: _splash
              ? SplashScreen(
                  key: const ValueKey('splash'),
                  onDone: () => setState(() => _splash = false),
                )
              : AppShell(
                  key: const ValueKey('home'),
                  settings: widget.settings,
                  store: widget.store,
                ),
        ),
      ),
    );
  }
}
