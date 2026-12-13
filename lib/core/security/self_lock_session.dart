/// Tracks whether App Lock itself is unlocked for the current session.
///
/// This is intentionally in-memory only: every fresh launch starts locked, and
/// the app relocks after it has been in the background for the configured
/// relock delay. No secret is stored here.
class SelfLockSession {
  SelfLockSession._();

  static final SelfLockSession instance = SelfLockSession._();

  bool _unlocked = false;
  DateTime? _leftAt;

  bool get isUnlocked => _unlocked;

  /// Called after a successful PIN/pattern/biometric unlock, or right after
  /// onboarding so the user is not immediately asked again.
  void markUnlocked() {
    _unlocked = true;
    _leftAt = null;
  }

  /// Called when App Lock leaves the foreground.
  void markLeft() {
    if (_unlocked) _leftAt = DateTime.now();
  }

  /// Whether the app should show its own lock screen right now.
  bool shouldLock(int delaySeconds) {
    if (!_unlocked) return true;
    final DateTime? leftAt = _leftAt;
    if (leftAt == null) return false;
    return DateTime.now().difference(leftAt).inSeconds >= delaySeconds;
  }

  /// Clears the session, for example after a full App Lock reset.
  void reset() {
    _unlocked = false;
    _leftAt = null;
  }
}
