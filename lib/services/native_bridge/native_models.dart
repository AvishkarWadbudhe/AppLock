class PairedDevice {
  const PairedDevice({required this.name, required this.address});

  final String name;
  final String address;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'name': name,
    'address': address,
  };

  factory PairedDevice.fromMap(Map<dynamic, dynamic> map) => PairedDevice(
    name: map['name'] as String? ?? 'Unknown device',
    address: map['address'] as String? ?? '',
  );
}

class AttemptState {
  const AttemptState({
    required this.failedAttempts,
    required this.lockoutRemainingMs,
  });

  final int failedAttempts;
  final int lockoutRemainingMs;

  bool get isLockedOut => lockoutRemainingMs > 0;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'failedAttempts': failedAttempts,
    'lockoutRemainingMs': lockoutRemainingMs,
  };

  factory AttemptState.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) {
      return const AttemptState(failedAttempts: 0, lockoutRemainingMs: 0);
    }
    return AttemptState(
      failedAttempts: (map['failedAttempts'] as num?)?.toInt() ?? 0,
      lockoutRemainingMs: (map['lockoutRemainingMs'] as num?)?.toInt() ?? 0,
    );
  }
}
