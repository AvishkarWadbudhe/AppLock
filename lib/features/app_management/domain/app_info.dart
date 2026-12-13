import 'dart:typed_data';

class AppInfo {
  const AppInfo({
    required this.packageName,
    required this.label,
    this.isSystem = false,
    this.isWork = false,
    this.icon,
    this.isNew = false,
  });

  final String packageName;
  final String label;
  final bool isSystem;
  final bool isWork;
  final Uint8List? icon;
  final bool isNew;

  AppInfo copyWith({
    String? packageName,
    String? label,
    bool? isSystem,
    bool? isWork,
    Uint8List? icon,
    bool? isNew,
  }) {
    return AppInfo(
      packageName: packageName ?? this.packageName,
      label: label ?? this.label,
      isSystem: isSystem ?? this.isSystem,
      isWork: isWork ?? this.isWork,
      icon: icon ?? this.icon,
      isNew: isNew ?? this.isNew,
    );
  }
}

class AppsSnapshot {
  const AppsSnapshot({required this.apps, this.newPackages = const <String>{}});

  final List<AppInfo> apps;
  final Set<String> newPackages;

  int get newCount => newPackages.length;
}
