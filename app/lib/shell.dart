import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'screens/saved_screen.dart';
import 'settings.dart';
import 'store.dart';

/// İki sekmeli ana iskelet: Hızlı Tarama ve Kayıtlı Taramalar.
/// Dar ekranda altta gezinme çubuğu, geniş ekranda solda ray.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.settings, required this.store});

  final AppSettings settings;
  final SavedStore store;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  static const _destinations = [
    (Icons.bolt_outlined, Icons.bolt_rounded, 'Hızlı Tarama'),
    (Icons.bookmarks_outlined, Icons.bookmarks_rounded, 'Kayıtlı Taramalar'),
  ];

  void _openSaved(SavedTarget t) {
    setState(() => _tab = 1);
    SavedScreen.openDetail(context, widget.settings, widget.store, t);
  }

  @override
  Widget build(BuildContext context) {
    final pages = IndexedStack(
      index: _tab,
      children: [
        HomeScreen(
          settings: widget.settings,
          store: widget.store,
          onOpenSaved: _openSaved,
        ),
        SavedScreen(settings: widget.settings, store: widget.store),
      ],
    );

    final wide = MediaQuery.sizeOf(context).width >= 760;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              labelType: NavigationRailLabelType.all,
              groupAlignment: -0.9,
              destinations: [
                for (final (icon, selected, label) in _destinations)
                  NavigationRailDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: Text(label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: pages),
          ],
        ),
      );
    }
    return Scaffold(
      body: pages,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        height: 64,
        destinations: [
          for (final (icon, selected, label) in _destinations)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}
