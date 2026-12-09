import 'dart:io';

import 'package:anyany_core/anyany_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kalıcı uygulama ayarları.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._prefs);

  final SharedPreferences _prefs;

  static Future<AppSettings> load() async =>
      AppSettings._(await SharedPreferences.getInstance());

  static bool get _isMobile => Platform.isIOS || Platform.isAndroid;

  /// Mobilde açık dosya/soket limitleri düşük olduğu için daha az.
  static int get defaultConcurrency => _isMobile ? 64 : 128;

  bool get disclaimerAccepted => _prefs.getBool('disclaimerAccepted') ?? false;
  set disclaimerAccepted(bool v) {
    _prefs.setBool('disclaimerAccepted', v);
    notifyListeners();
  }

  ThemeMode get themeMode =>
      ThemeMode.values[_prefs.getInt('themeMode') ?? ThemeMode.system.index];
  set themeMode(ThemeMode v) {
    _prefs.setInt('themeMode', v.index);
    notifyListeners();
  }

  int get concurrency => _prefs.getInt('concurrency') ?? defaultConcurrency;
  set concurrency(int v) {
    _prefs.setInt('concurrency', v);
    notifyListeners();
  }

  int get timeoutMs => _prefs.getInt('timeoutMs') ?? 1000;
  set timeoutMs(int v) {
    _prefs.setInt('timeoutMs', v);
    notifyListeners();
  }

  bool get grabBanners => _prefs.getBool('grabBanners') ?? true;
  set grabBanners(bool v) {
    _prefs.setBool('grabBanners', v);
    notifyListeners();
  }

  bool get resolveHostnames => _prefs.getBool('resolveHostnames') ?? true;
  set resolveHostnames(bool v) {
    _prefs.setBool('resolveHostnames', v);
    notifyListeners();
  }

  String get lastProfile => _prefs.getString('lastProfile') ?? 'top100';
  set lastProfile(String v) => _prefs.setString('lastProfile', v);

  String get customPorts => _prefs.getString('customPorts') ?? '22,80,443';
  set customPorts(String v) => _prefs.setString('customPorts', v);

  /// Ayarlardaki değerlerle tarama seçenekleri.
  ScanOptions scanOptions() => ScanOptions(
    concurrency: concurrency,
    timeout: Duration(milliseconds: timeoutMs),
    discoveryTimeout: Duration(milliseconds: (timeoutMs * 1.2).round()),
    grabBanners: grabBanners,
    resolveHostnames: resolveHostnames,
  );

  void resetScanDefaults() {
    _prefs.remove('concurrency');
    _prefs.remove('timeoutMs');
    _prefs.remove('grabBanners');
    _prefs.remove('resolveHostnames');
    notifyListeners();
  }
}
