import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/biometric_service.dart';
import '../../../core/security/secure_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_formatters.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/pattern_lock.dart';
import '../../../core/widgets/pin_dots.dart';
import '../../../core/widgets/pin_keypad.dart';
import '../../../services/native_bridge/native_bridge.dart';
import '../../../services/native_bridge/native_models.dart';
import '../../security_logs/domain/security_event.dart';
import '../../settings/domain/app_settings.dart';
import '../domain/lock_entry.dart';

enum _LockMode { pin, recovery, resetPin, decoy }

class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.entry,
    this.preview = false,
    this.onPreviewUnlocked,
    this.onPreviewClose,
    this.onUnlocked,
    this.dismissible = false,
  });

  final LockEntry entry;
  final bool preview;
  final VoidCallback? onPreviewUnlocked;
  final VoidCallback? onPreviewClose;

  /// When set, the screen acts as App Lock's own entry gate: a successful
  /// unlock calls this callback instead of finishing a protected-app lock.
  final VoidCallback? onUnlocked;

  /// Whether the system back gesture may dismiss the screen.
  final bool dismissible;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _recoveryController = TextEditingController();

  late final AnimationController _shakeController;
  late final Animation<double> _shake;

  Timer? _timer;
  DateTime _now = DateTime.now();

  _LockMode _mode = _LockMode.pin;
  String _pin = '';
  String _newPin = '';
  String? _firstPattern;
  int _resetStage = 0;
  String? _error;
  bool _busy = false;
  bool _biometricBusy = false;
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  bool get _usesPattern => widget.entry.unlockMethod == UnlockMethod.pattern;

  int get _pinLength => widget.entry.pinLength;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _shake = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 0,
          end: -12,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: -12,
          end: 10,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 10,
          end: -7,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: -7,
          end: 5,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(
          begin: 5,
          end: 0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 1,
      ),
    ]).animate(_shakeController);

    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
    _loadAttemptState();
    if (!widget.preview && widget.entry.biometricEnabled) {
      Timer(const Duration(milliseconds: 900), () {
        if (mounted && !_isLockedOut) _authenticateWithBiometrics();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shakeController.dispose();
    _recoveryController.dispose();
    super.dispose();
  }

  void _tick(Timer timer) {
    if (!mounted) return;
    final DateTime now = DateTime.now();
    final bool lockoutActive =
        _lockoutUntil != null && _lockoutUntil!.isAfter(now);
    if (lockoutActive) {
      setState(() => _now = now);
    } else {
      if (_lockoutUntil != null) {
        setState(() {
          _lockoutUntil = null;
          _error = null;
          _failedAttempts = 0;
          _now = now;
        });
      } else if (now.second % 20 == 0) {
        setState(() => _now = now);
      }
    }
  }

  Future<void> _loadAttemptState() async {
    if (widget.preview) return;
    final AttemptState state = widget.onUnlocked != null
        ? await NativeBridge.instance.getAppAttemptState()
        : await NativeBridge.instance.getAttemptState();
    if (!mounted) return;
    setState(() {
      _failedAttempts = state.failedAttempts;
      if (state.lockoutRemainingMs > 0) {
        _lockoutUntil = DateTime.now().add(
          Duration(milliseconds: state.lockoutRemainingMs),
        );
      }
    });
  }

  bool get _isLockedOut =>
      _lockoutUntil != null && _lockoutUntil!.isAfter(DateTime.now());

  String get _lockoutLabel {
    if (_lockoutUntil == null) return 'Too many attempts';
    final int seconds = math.max(
      0,
      _lockoutUntil!.difference(DateTime.now()).inSeconds,
    );
    return 'Too many attempts. Try again in 0:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _onDigit(String digit) async {
    if (_usesPattern) return;
    if (_busy || _isLockedOut) return;
    if (_mode == _LockMode.resetPin) {
      await _onResetDigit(digit);
      return;
    }
    if (_mode != _LockMode.pin) return;
    if (_pin.length >= _pinLength) return;

    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length < _pinLength) return;

    final String entered = _pin;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;

    final bool valid = await SecureStore.instance.verifyPin(entered);
    if (!mounted) return;

    if (valid) {
      await _completeUnlock();
      return;
    }

    bool isDecoy = false;
    if (widget.entry.fakePinEnabled) {
      isDecoy = await SecureStore.instance.verifyFakePin(entered);
      if (!mounted) return;
    }

    if (isDecoy) {
      HapticFeedback.mediumImpact();
      await NativeBridge.instance.logDecoyAttempt(
        widget.entry.packageName,
        widget.entry.appLabel,
      );
      if (!mounted) return;
      setState(() {
        _pin = '';
        _busy = false;
        _error = null;
        _mode = _LockMode.decoy;
      });
      return;
    }

    await _handleFailure();
  }

  Future<void> _onPattern(List<int> pattern) async {
    if (_busy || _isLockedOut) return;
    if (_mode == _LockMode.resetPin) {
      await _onResetPattern(pattern);
      return;
    }
    if (_mode != _LockMode.pin) return;

    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;

    final bool valid = await SecureStore.instance.verifyPattern(pattern);
    if (!mounted) return;
    if (valid) {
      await _completeUnlock();
      return;
    }
    await _handleFailure();
  }

  Future<void> _onResetPattern(List<int> pattern) async {
    if (_busy) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;

    if (_resetStage == 0) {
      setState(() {
        _firstPattern = pattern.join('-');
        _resetStage = 1;
        _busy = false;
        _error = null;
      });
      return;
    }

    if (pattern.join('-') != _firstPattern) {
      HapticFeedback.heavyImpact();
      _shakeController.forward(from: 0);
      setState(() {
        _busy = false;
        _error = 'Patterns did not match. Try again.';
      });
      return;
    }

    await SecureStore.instance.savePattern(pattern);
    await NativeBridge.instance.logLockEvent(
      SecurityEventType.recoveryUsed,
      packageName: widget.entry.packageName,
      appLabel: widget.entry.appLabel,
      details: 'Pattern reset with recovery code',
    );
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    await _completeUnlock();
  }

  Future<void> _onResetDigit(String digit) async {
    if (_pin.length >= _pinLength) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length < _pinLength) return;

    final String entered = _pin;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) return;

    if (_resetStage == 0) {
      setState(() {
        _newPin = entered;
        _pin = '';
        _resetStage = 1;
        _busy = false;
      });
      return;
    }

    if (entered != _newPin) {
      HapticFeedback.heavyImpact();
      _shakeController.forward(from: 0);
      setState(() {
        _pin = '';
        _busy = false;
        _error = 'PINs did not match. Try again.';
      });
      return;
    }

    await SecureStore.instance.savePin(entered);
    await NativeBridge.instance.logLockEvent(
      SecurityEventType.recoveryUsed,
      packageName: widget.entry.packageName,
      appLabel: widget.entry.appLabel,
      details: 'PIN reset with recovery code',
    );
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    await _completeUnlock();
  }

  Future<void> _handleFailure() async {
    HapticFeedback.heavyImpact();
    _shakeController.forward(from: 0);

    AttemptState state;
    if (widget.preview) {
      _failedAttempts += 1;
      final bool locked = _failedAttempts >= AppConstants.maxAttempts;
      if (locked) {
        _lockoutUntil = DateTime.now().add(
          const Duration(seconds: AppConstants.lockoutSeconds),
        );
      }
      state = AttemptState(
        failedAttempts: _failedAttempts,
        lockoutRemainingMs: locked
            ? _lockoutUntil!.difference(DateTime.now()).inMilliseconds
            : 0,
      );
    } else if (widget.onUnlocked != null) {
      state = await NativeBridge.instance.recordAppFailedAttempt();
    } else {
      state = await NativeBridge.instance.recordFailedAttempt();
    }
    if (!mounted) return;

    final int remaining = AppConstants.maxAttempts - state.failedAttempts;
    final String noun = _usesPattern ? 'pattern' : 'PIN';
    setState(() {
      _failedAttempts = state.failedAttempts;
      _pin = '';
      _firstPattern = null;
      _busy = false;
      if (state.lockoutRemainingMs > 0) {
        _lockoutUntil = DateTime.now().add(
          Duration(milliseconds: state.lockoutRemainingMs),
        );
        _error = null;
      } else if (remaining <= 0) {
        _error = 'Incorrect $noun.';
      } else {
        _error =
            'Incorrect $noun. $remaining '
            '${remaining == 1 ? 'attempt' : 'attempts'} left.';
      }
    });
  }

  Future<void> _completeUnlock() async {
    if (widget.onUnlocked != null) {
      await NativeBridge.instance.resetAppAttempts();
      widget.onUnlocked!.call();
      return;
    }
    await NativeBridge.instance.resetFailedAttempts();
    if (widget.preview) {
      widget.onPreviewUnlocked?.call();
      return;
    }
    await NativeBridge.instance.unlockProtectedApp();
  }

  Future<void> _authenticateWithBiometrics() async {
    if (_biometricBusy || _busy || _isLockedOut) return;
    if (!widget.entry.biometricEnabled) return;
    setState(() => _biometricBusy = true);
    final bool success = await BiometricService.instance.authenticate(
      reason: 'Unlock ${widget.entry.appLabel}',
    );
    if (!mounted) return;
    setState(() => _biometricBusy = false);
    if (success) {
      HapticFeedback.mediumImpact();
      await _completeUnlock();
    }
  }

  Future<void> _verifyRecovery() async {
    if (_busy) return;
    final String code = _recoveryController.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final bool valid = await SecureStore.instance.verifyRecoveryCode(code);
    if (!mounted) return;
    if (valid) {
      setState(() {
        _busy = false;
        _mode = _LockMode.resetPin;
        _resetStage = 0;
        _pin = '';
        _newPin = '';
        _firstPattern = null;
        _error = null;
      });
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _busy = false;
        _error = 'That recovery code is not valid.';
      });
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == _LockMode.decoy) {
      return Theme(
        data: AppTheme.dark(),
        child: _CalculatorScreen(
          onClose: () => setState(() {
            _mode = _LockMode.pin;
            _pin = '';
            _error = null;
          }),
        ),
      );
    }

    return Theme(
      data: AppTheme.dark(),
      child: PopScope(
        canPop: widget.preview || widget.dismissible,
        child: Scaffold(
          backgroundColor: AppColors.darkBackground,
          body: Stack(
            children: <Widget>[
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Color(0xFF101623),
                        Color(0xFF0A0D14),
                        Color(0xFF06070B),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: -130,
                right: -80,
                child: Container(
                  width: 320,
                  height: 320,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        AppColors.blue.withValues(alpha: 0.22),
                        AppColors.blue.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -120,
                left: -100,
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        AppColors.violet.withValues(alpha: 0.14),
                        AppColors.violet.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
                          child: Column(
                            children: <Widget>[
                              _buildTopBar(),
                              const SizedBox(height: 18),
                              Text(
                                AppFormatters.clockWithPeriod(_now),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 46,
                                  fontWeight: FontWeight.w200,
                                  letterSpacing: -1.5,
                                  height: 1.05,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppFormatters.dateLong(_now),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.2,
                                ),
                              ),
                              const SizedBox(height: 26),
                              if (_mode == _LockMode.recovery)
                                _buildRecovery()
                              else
                                _buildUnlockBody(),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(
                                    Icons.phonelink_lock_rounded,
                                    size: 13,
                                    color: Colors.white.withValues(alpha: 0.32),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Verified on this device',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.32,
                                      ),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Row(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.shield_rounded,
                color: Color(0xFF7BB8FF),
                size: 14,
              ),
              const SizedBox(width: 5),
              Text(
                'APP LOCK',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        if (widget.preview)
          IconButton(
            onPressed: widget.onPreviewClose,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.08),
            ),
            icon: Icon(
              Icons.close_rounded,
              size: 20,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        if (_mode == _LockMode.recovery || _mode == _LockMode.resetPin)
          TextButton(
            onPressed: () => setState(() {
              _mode = _LockMode.pin;
              _pin = '';
              _newPin = '';
              _firstPattern = null;
              _resetStage = 0;
              _error = null;
              _recoveryController.clear();
            }),
            child: const Text('Cancel'),
          ),
      ],
    );
  }

  Widget _buildUnlockBody() {
    final bool resetting = _mode == _LockMode.resetPin;
    final String title = resetting
        ? (_usesPattern
              ? (_resetStage == 0
                    ? 'Draw a new pattern'
                    : 'Confirm new pattern')
              : (_resetStage == 0 ? 'Create a new PIN' : 'Confirm new PIN'))
        : 'Unlock ${widget.entry.appLabel}';
    final String subtitle = resetting
        ? (_usesPattern
              ? (_resetStage == 0
                    ? 'Recovery code verified. Draw a pattern with at least 4 dots.'
                    : 'Draw the new pattern again.')
              : (_resetStage == 0
                    ? 'Recovery code verified. Choose a new '
                          '$_pinLength-digit PIN.'
                    : 'Enter the new PIN again.'))
        : _isLockedOut
        ? _lockoutLabel
        : _usesPattern
        ? 'Draw your pattern to continue'
        : 'Enter your PIN to continue';

    return Column(
      children: <Widget>[
        AppIcon(
          label: widget.entry.appLabel,
          icon: widget.entry.icon,
          size: 64,
          radius: 20,
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 23,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _isLockedOut && !resetting
                ? const Color(0xFFFFB4B6)
                : Colors.white.withValues(alpha: 0.55),
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 24),
        if (_usesPattern)
          AnimatedBuilder(
            animation: _shake,
            builder: (BuildContext context, Widget? child) =>
                Transform.translate(
                  offset: Offset(_shake.value, 0),
                  child: child,
                ),
            child: PatternLock(
              key: ValueKey<String>('lock-pattern-$_resetStage'),
              onCompleted: _onPattern,
              enabled: !_busy && !_isLockedOut,
              error: _error != null,
              maxWidth: 292,
            ),
          )
        else
          AnimatedBuilder(
            animation: _shake,
            builder: (BuildContext context, Widget? child) =>
                Transform.translate(
                  offset: Offset(_shake.value, 0),
                  child: child,
                ),
            child: PinDots(
              length: _pinLength,
              filled: _pin.length,
              error: _error != null,
            ),
          ),
        const SizedBox(height: 8),
        SizedBox(
          height: 20,
          child: _error == null || _isLockedOut
              ? null
              : Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFF8A8D),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
        ),
        if (_usesPattern) ...<Widget>[
          Text(
            'Connect at least 4 dots',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.35),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
        ] else ...<Widget>[
          const SizedBox(height: 4),
          PinKeypad(
            onDigit: _onDigit,
            onBackspace: _backspace,
            onBiometric:
                widget.entry.biometricEnabled && !resetting && !_isLockedOut
                ? _authenticateWithBiometrics
                : null,
            enabled: !_busy && !_isLockedOut,
            maxWidth: 318,
          ),
        ],
        if (!resetting && widget.entry.biometricEnabled) ...<Widget>[
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _isLockedOut || _biometricBusy
                ? null
                : _authenticateWithBiometrics,
            icon: _biometricBusy
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF7BB8FF),
                    ),
                  )
                : const Icon(Icons.fingerprint_rounded, size: 19),
            label: const Text('Use biometrics'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF7BB8FF),
            ),
          ),
        ],
        if (!resetting) ...<Widget>[
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => setState(() {
              _mode = _LockMode.recovery;
              _pin = '';
              _firstPattern = null;
              _error = null;
            }),
            child: Text(
              _usesPattern
                  ? 'Forgot pattern? Use recovery code'
                  : 'Forgot PIN? Use recovery code',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRecovery() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.blue.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.key_rounded,
              color: Color(0xFF7BB8FF),
              size: 30,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Recover access',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Enter the recovery code you saved during setup.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.55),
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 22),
          TextField(
            controller: _recoveryController,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(
              color: Colors.white,
              letterSpacing: 1.5,
              fontFamily: 'monospace',
            ),
            decoration: InputDecoration(
              hintText: 'XXXX-XXXX-XXXX-XXXX',
              hintStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.25),
                letterSpacing: 1.5,
              ),
              prefixIcon: Icon(
                Icons.password_rounded,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            onSubmitted: (_) => _verifyRecovery(),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 20,
            child: _error == null
                ? null
                : Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFFF8A8D),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _verifyRecovery,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Verify recovery code'),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: Colors.white.withValues(alpha: 0.4),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Recovery codes are single-purpose and stored as a secure hash. Enter it without spaces or dashes if needed.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 10.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _CalculatorScreen extends StatefulWidget {
  const _CalculatorScreen({required this.onClose});

  final VoidCallback onClose;

  @override
  State<_CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<_CalculatorScreen> {
  String _display = '0';
  double? _stored;
  String? _operation;
  String _expression = '';
  bool _startNewNumber = true;
  bool _error = false;

  void _press(String key) {
    HapticFeedback.selectionClick();
    if (key == 'AC') {
      setState(() {
        _display = '0';
        _stored = null;
        _operation = null;
        _expression = '';
        _startNewNumber = true;
        _error = false;
      });
      return;
    }
    if (key == '+/-') {
      setState(() {
        if (_display != '0') {
          _display = _display.startsWith('-')
              ? _display.substring(1)
              : '-$_display';
        }
      });
      return;
    }
    if (key == '%') {
      final double? value = double.tryParse(_display);
      if (value != null) {
        setState(() {
          _display = _format(value / 100);
          _startNewNumber = true;
        });
      }
      return;
    }
    if (key == '÷' || key == '×' || key == '−' || key == '+') {
      final double? current = double.tryParse(_display);
      if (current == null) return;
      setState(() {
        if (_operation != null && !_startNewNumber) {
          _calculate();
        }
        _stored = double.tryParse(_display);
        _operation = key;
        _expression = '${_format(_stored ?? 0)} $key';
        _startNewNumber = true;
        _error = false;
      });
      return;
    }
    if (key == '=') {
      setState(() {
        _calculate();
        _expression = '';
        _operation = null;
        _stored = null;
        _startNewNumber = true;
      });
      return;
    }
    if (key == '.') {
      setState(() {
        if (_startNewNumber) {
          _display = '0.';
          _startNewNumber = false;
        } else if (!_display.contains('.')) {
          _display += '.';
        }
      });
      return;
    }

    setState(() {
      if (_error) {
        _display = key;
        _error = false;
        _startNewNumber = false;
        _expression = '';
        _stored = null;
        _operation = null;
        return;
      }
      if (_startNewNumber) {
        _display = key;
        _startNewNumber = false;
      } else if (_display == '0') {
        _display = key;
      } else if (_display.length < 12) {
        _display += key;
      }
    });
  }

  void _calculate() {
    final double? current = double.tryParse(_display);
    if (_stored == null || _operation == null || current == null) return;
    double result;
    switch (_operation) {
      case '+':
        result = _stored! + current;
      case '−':
        result = _stored! - current;
      case '×':
        result = _stored! * current;
      case '÷':
        if (current == 0) {
          _display = 'Cannot divide by 0';
          _error = true;
          _stored = null;
          _operation = null;
          return;
        }
        result = _stored! / current;
      default:
        return;
    }
    _display = _format(result);
    _stored = result;
  }

  String _format(double value) {
    if (value.isNaN || value.isInfinite) return 'Error';
    if (value == value.truncateToDouble() && value.abs() < 1e15) {
      return value.toInt().toString();
    }
    String text = value.toStringAsPrecision(10);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'0+$'), '');
      text = text.replaceFirst(RegExp(r'\.$'), '');
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A0B0E),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Text(
                      'Calculator',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: widget.onClose,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white38,
                        size: 20,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          _expression,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _display,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 66,
                              fontWeight: FontWeight.w300,
                              letterSpacing: -2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    children: <Widget>[
                      _row(<String>['AC', '+/-', '%', '÷']),
                      _row(<String>['7', '8', '9', '×']),
                      _row(<String>['4', '5', '6', '−']),
                      _row(<String>['1', '2', '3', '+']),
                      _row(<String>['0', '.', '='], last: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(List<String> keys, {bool last = false}) {
    return Expanded(
      child: Row(
        children: <Widget>[
          for (int index = 0; index < keys.length; index++) ...<Widget>[
            Expanded(
              flex: last && keys[index] == '0' ? 2 : 1,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: _key(keys[index]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _key(String label) {
    final bool operator = <String>['÷', '×', '−', '+', '='].contains(label);
    final bool function = <String>['AC', '+/-', '%'].contains(label);
    final bool equals = label == '=';
    final Color background = equals
        ? AppColors.blue
        : operator
        ? const Color(0xFF1B2A3A)
        : function
        ? const Color(0xFF1E2026)
        : const Color(0xFF15171C);
    final Color foreground = equals
        ? Colors.white
        : operator
        ? const Color(0xFF7BB8FF)
        : function
        ? const Color(0xFF9AA0AC)
        : Colors.white;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _press(label),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: operator || function ? 24 : 26,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
