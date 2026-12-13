import 'package:hive_flutter/hive_flutter.dart';

import '../../features/app_management/domain/locked_app.dart';
import '../../features/settings/domain/app_settings.dart';

/// Local persistence backed by Hive.
///
/// Only non-secret configuration is stored here. PIN hashes live in secure
/// storage.
class AppStorage {
  AppStorage._(this._settingsBox, this._appsBox, this._metaBox);

  final Box<dynamic> _settingsBox;
  final Box<dynamic> _appsBox;
  final Box<dynamic> _metaBox;

  static Future<AppStorage> initialize() async {
    await Hive.initFlutter();
    final Box<dynamic> settings = await Hive.openBox<dynamic>(
      'applock_settings',
    );
    final Box<dynamic> apps = await Hive.openBox<dynamic>('applock_apps');
    final Box<dynamic> meta = await Hive.openBox<dynamic>('applock_meta');
    return AppStorage._(settings, apps, meta);
  }

  AppSettings loadSettings() {
    final dynamic raw = _settingsBox.get('config');
    if (raw is Map) return AppSettings.fromMap(raw);
    return const AppSettings();
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _settingsBox.put('config', settings.toMap());
  }

  List<LockedApp> loadLockedApps() {
    final List<LockedApp> apps = _appsBox.values
        .whereType<Map<dynamic, dynamic>>()
        .map(LockedApp.fromMap)
        .where((LockedApp app) => app.packageName.isNotEmpty)
        .toList();
    apps.sort(
      (LockedApp a, LockedApp b) =>
          a.label.toLowerCase().compareTo(b.label.toLowerCase()),
    );
    return apps;
  }

  Future<void> saveLockedApps(List<LockedApp> apps) async {
    await _appsBox.clear();
    for (final LockedApp app in apps) {
      await _appsBox.put(app.packageName, app.toMap());
    }
  }

  Set<String> loadKnownPackages() {
    final dynamic raw = _metaBox.get('knownPackages');
    if (raw is List) return raw.whereType<String>().toSet();
    return <String>{};
  }

  Future<void> saveKnownPackages(Set<String> packages) async {
    await _metaBox.put('knownPackages', packages.toList()..sort());
  }

  Future<void> resetLocalData() async {
    await _settingsBox.clear();
    await _appsBox.clear();
    await _metaBox.clear();
  }
}
