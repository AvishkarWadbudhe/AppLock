import '../../../services/native_bridge/native_bridge.dart';
import '../domain/security_event.dart';

/// Reads activity from the native store so events survive across processes and
/// are also visible to the lock screen.
class SecurityLogRepository {
  SecurityLogRepository({NativeBridge? bridge})
    : _bridge = bridge ?? NativeBridge.instance;

  final NativeBridge _bridge;
  final List<SecurityEvent> _memory = <SecurityEvent>[];

  Future<List<SecurityEvent>> fetch() async {
    if (!_bridge.isAndroid) {
      final List<SecurityEvent> copy = List<SecurityEvent>.from(_memory)
        ..sort(
          (SecurityEvent a, SecurityEvent b) =>
              b.timestamp.compareTo(a.timestamp),
        );
      return copy;
    }
    return _bridge.getSecurityEvents();
  }

  Future<void> add(SecurityEvent event) async {
    if (_bridge.isAndroid) {
      await _bridge.addSecurityEvent(event);
    } else {
      _memory.insert(0, event);
      if (_memory.length > 200) {
        _memory.removeRange(200, _memory.length);
      }
    }
  }

  Future<void> clear() async {
    _memory.clear();
    if (_bridge.isAndroid) {
      await _bridge.clearSecurityEvents();
    }
  }

  Future<List<SecurityEvent>> seedPreviewEvents() async {
    if (_memory.isNotEmpty) return fetch();
    _memory.addAll(<SecurityEvent>[
      SecurityEvent.create(
        type: SecurityEventType.monitoringStarted,
        details: 'Protection service is active',
        timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
      ),
      SecurityEvent.create(
        type: SecurityEventType.unlockSuccess,
        appLabel: 'Instagram',
        details: 'Instagram',
        timestamp: DateTime.now().subtract(const Duration(minutes: 26)),
      ),
      SecurityEvent.create(
        type: SecurityEventType.unlockFailed,
        appLabel: 'Samsung Wallet',
        details: 'Incorrect PIN entered once',
        timestamp: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      SecurityEvent.create(
        type: SecurityEventType.appLocked,
        appLabel: 'WhatsApp',
        details: 'WhatsApp',
        timestamp: DateTime.now().subtract(const Duration(hours: 5)),
      ),
    ]);
    return fetch();
  }
}
