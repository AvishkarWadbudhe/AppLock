import 'package:flutter/foundation.dart';

import '../domain/app_info.dart';
import '../../../services/native_bridge/native_bridge.dart';
import '../../../services/storage/app_storage.dart';

/// Loads installed apps and flags packages that appeared since the last scan.
class AppRepository {
  AppRepository(this._storage, {NativeBridge? bridge})
    : _bridge = bridge ?? NativeBridge.instance;

  final AppStorage _storage;
  final NativeBridge _bridge;

  Future<AppsSnapshot> load() async {
    List<AppInfo> apps = await _bridge.getInstalledApps();
    final Set<String> known = _storage.loadKnownPackages();
    final Set<String> current = apps
        .map((AppInfo app) => app.packageName)
        .toSet();

    Set<String> newPackages = <String>{};
    if (known.isNotEmpty) {
      newPackages = current.difference(known);
    }

    if (newPackages.isNotEmpty) {
      apps = apps
          .map(
            (AppInfo app) =>
                app.copyWith(isNew: newPackages.contains(app.packageName)),
          )
          .toList();
    }

    await _storage.saveKnownPackages(current);
    debugPrint('AppRepository: ${apps.length} apps, ${newPackages.length} new');
    return AppsSnapshot(apps: apps, newPackages: newPackages);
  }
}
