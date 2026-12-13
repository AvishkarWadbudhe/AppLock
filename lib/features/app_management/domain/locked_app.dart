class LockedApp {
  const LockedApp({
    required this.packageName,
    required this.label,
    required this.lockedAt,
  });

  final String packageName;
  final String label;
  final DateTime lockedAt;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'packageName': packageName,
    'label': label,
    'lockedAt': lockedAt.millisecondsSinceEpoch,
  };

  factory LockedApp.fromMap(Map<dynamic, dynamic> map) => LockedApp(
    packageName: map['packageName'] as String? ?? '',
    label: map['label'] as String? ?? 'Unknown app',
    lockedAt: DateTime.fromMillisecondsSinceEpoch(
      (map['lockedAt'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    ),
  );
}
