import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'settings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  runApp(AnyAnyApp(settings: settings));
}

class AnyAnyApp extends StatefulWidget {
  const AnyAnyApp({super.key, required this.settings, this.showSplash = true});

  final AppSettings settings;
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
              : HomeScreen(
                  key: const ValueKey('home'),
                  settings: widget.settings,
                ),
        ),
      ),
    );
  }
}
