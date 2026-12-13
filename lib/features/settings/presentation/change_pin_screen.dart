import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/pin_hasher.dart';
import '../../../core/security/secure_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/pattern_lock.dart';
import '../../../core/widgets/pin_dots.dart';
import '../../../core/widgets/pin_keypad.dart';
import '../../../providers/app_providers.dart';
import '../domain/app_settings.dart';

enum _ChangePinStage { verify, recovery, newPin, confirmPin, done }

class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});

  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends ConsumerState<ChangePinScreen> {
  final TextEditingController _recoveryController = TextEditingController();

  _ChangePinStage _stage = _ChangePinStage.verify;
  late int _pinLength;
  String _entry = '';
  String _newPin = '';
  List<int>? _newPattern;
  String? _error;
  bool _busy = false;
  String? _recoveryCode;
  bool _recoverySaved = false;
  UnlockMethod? _selectedMethod;

  UnlockMethod get _currentMethod =>
      ref.read(settingsControllerProvider).unlockMethod;
  UnlockMethod get _chosenMethod => _selectedMethod ?? _currentMethod;

  @override
  void initState() {
    super.initState();
    _pinLength = ref.read(settingsControllerProvider).pinLength;
  }

  @override
  void dispose() {
    _recoveryController.dispose();
    super.dispose();
  }

  String get _title => switch (_stage) {
    _ChangePinStage.verify =>
      _currentMethod == UnlockMethod.pattern
          ? 'Draw your current pattern'
          : 'Enter current PIN',
    _ChangePinStage.recovery => 'Use recovery code',
    _ChangePinStage.newPin =>
      _chosenMethod == UnlockMethod.pattern
          ? 'Draw a new pattern'
          : 'Create a new PIN',
    _ChangePinStage.confirmPin =>
      _chosenMethod == UnlockMethod.pattern
          ? 'Confirm new pattern'
          : 'Confirm new PIN',
    _ChangePinStage.done =>
      _chosenMethod == UnlockMethod.pattern ? 'Pattern updated' : 'PIN updated',
  };

  String get _subtitle => switch (_stage) {
    _ChangePinStage.verify =>
      'Confirm your identity before changing security settings.',
    _ChangePinStage.recovery =>
      'Enter the recovery code you saved during setup.',
    _ChangePinStage.newPin =>
      _chosenMethod == UnlockMethod.pattern
          ? 'Connect at least 4 dots for your new unlock pattern.'
          : 'Choose a new $_pinLength-digit PIN for unlocking protected apps.',
    _ChangePinStage.confirmPin =>
      _chosenMethod == UnlockMethod.pattern
          ? 'Draw the new pattern again to make sure it is correct.'
          : 'Enter the new PIN again to make sure it is correct.',
    _ChangePinStage.done =>
      'Save this new recovery code. The previous one no longer works.',
  };

  Future<void> _onDigit(String digit) async {
    if (_stage == _ChangePinStage.verify
        ? _currentMethod == UnlockMethod.pattern
        : _chosenMethod == UnlockMethod.pattern) {
      return;
    }
    if (_busy || _entry.length >= _pinLength) return;
    setState(() {
      _entry += digit;
      _error = null;
    });
    if (_entry.length < _pinLength) return;

    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 160));
    if (!mounted) return;

    final String entered = _entry;

    if (_stage == _ChangePinStage.verify) {
      final bool valid = await SecureStore.instance.verifyPin(entered);
      if (!mounted) return;
      if (valid) {
        HapticFeedback.mediumImpact();
        setState(() {
          _stage = _ChangePinStage.newPin;
          _selectedMethod = _currentMethod;
          _entry = '';
          _busy = false;
          _error = null;
        });
      } else {
        HapticFeedback.heavyImpact();
        setState(() {
          _entry = '';
          _busy = false;
          _error = 'Incorrect PIN. Try again.';
        });
      }
      return;
    }

    if (_stage == _ChangePinStage.newPin) {
      setState(() {
        _newPin = entered;
        _entry = '';
        _stage = _ChangePinStage.confirmPin;
        _busy = false;
        _error = null;
      });
      return;
    }

    if (_stage == _ChangePinStage.confirmPin) {
      if (entered != _newPin) {
        HapticFeedback.heavyImpact();
        setState(() {
          _entry = '';
          _busy = false;
          _error = 'PINs did not match. Try again.';
        });
        return;
      }
      await _completeCredential(pin: entered);
      return;
    }

    setState(() => _busy = false);
  }

  Future<void> _onPattern(List<int> pattern) async {
    if (_busy) return;

    if (_stage == _ChangePinStage.verify) {
      setState(() => _busy = true);
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (!mounted) return;
      final bool valid = await SecureStore.instance.verifyPattern(pattern);
      if (!mounted) return;
      if (valid) {
        HapticFeedback.mediumImpact();
        setState(() {
          _stage = _ChangePinStage.newPin;
          _selectedMethod = _currentMethod;
          _busy = false;
          _error = null;
        });
      } else {
        HapticFeedback.heavyImpact();
        setState(() {
          _busy = false;
          _error = 'Incorrect pattern. Try again.';
        });
      }
      return;
    }

    if (_stage == _ChangePinStage.newPin) {
      HapticFeedback.selectionClick();
      setState(() {
        _newPattern = pattern;
        _stage = _ChangePinStage.confirmPin;
        _busy = false;
        _error = null;
      });
      return;
    }

    if (_stage == _ChangePinStage.confirmPin) {
      if (pattern.join('-') != (_newPattern ?? <int>[]).join('-')) {
        HapticFeedback.heavyImpact();
        setState(() {
          _busy = false;
          _error = 'Patterns did not match. Try again.';
        });
        return;
      }
      await _completeCredential(pattern: pattern);
    }
  }

  Future<void> _completeCredential({String? pin, List<int>? pattern}) async {
    final SettingsController settings = ref.read(
      settingsControllerProvider.notifier,
    );
    final int previousPinLength = ref
        .read(settingsControllerProvider)
        .pinLength;
    final bool pinLengthChanged =
        _chosenMethod == UnlockMethod.pin && _pinLength != previousPinLength;

    if (_chosenMethod == UnlockMethod.pattern) {
      await SecureStore.instance.savePattern(pattern!);
      await SecureStore.instance.removePin();
    } else {
      await SecureStore.instance.savePin(pin!);
      await SecureStore.instance.removePattern();
    }
    final String recovery = PinHasher.generateRecoveryCode();
    await SecureStore.instance.saveRecoveryCode(recovery);

    // A decoy PIN only works at the real PIN length, so remove it when the
    // real PIN length changes instead of leaving an unreachable decoy behind.
    if (pinLengthChanged &&
        ref.read(settingsControllerProvider).fakePinEnabled) {
      await SecureStore.instance.removeFakePin();
      await settings.setFakePinEnabled(false);
    }

    await settings.setUnlockMethod(
      _chosenMethod,
      pinLength: _chosenMethod == UnlockMethod.pin ? _pinLength : null,
    );
    await settings.resetAfterPinChange();
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _entry = '';
      _busy = false;
      _error = null;
      _recoveryCode = recovery;
      _stage = _ChangePinStage.done;
    });
  }

  void _onMethodChanged(UnlockMethod method) {
    if (_stage != _ChangePinStage.newPin || method == _chosenMethod) return;
    setState(() {
      _selectedMethod = method;
      _pinLength = ref.read(settingsControllerProvider).pinLength;
      _entry = '';
      _newPin = '';
      _newPattern = null;
      _error = null;
    });
  }

  Future<void> _verifyRecovery() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final bool valid = await SecureStore.instance.verifyRecoveryCode(
      _recoveryController.text,
    );
    if (!mounted) return;
    if (valid) {
      setState(() {
        _stage = _ChangePinStage.newPin;
        _selectedMethod = _currentMethod;
        _busy = false;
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
    if (_entry.isEmpty) return;
    setState(() => _entry = _entry.substring(0, _entry.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final UnlockMethod currentMethod = ref
        .watch(settingsControllerProvider)
        .unlockMethod;
    final bool verifyPattern =
        _stage == _ChangePinStage.verify &&
        currentMethod == UnlockMethod.pattern;
    final bool createPattern =
        _stage != _ChangePinStage.verify &&
        _chosenMethod == UnlockMethod.pattern;
    final bool showPattern = verifyPattern || createPattern;
    final bool showCredential =
        _stage != _ChangePinStage.done && _stage != _ChangePinStage.recovery;
    final UnlockMethod iconMethod = _stage == _ChangePinStage.verify
        ? currentMethod
        : _chosenMethod;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
        ),
        title: const Text('Change unlock method'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
              child: Column(
                children: <Widget>[
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _stage == _ChangePinStage.done
                          ? Icons.verified_user_rounded
                          : _stage == _ChangePinStage.recovery
                          ? Icons.key_rounded
                          : iconMethod.icon,
                      color: theme.colorScheme.primary,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _title,
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  if (_stage == _ChangePinStage.done)
                    _buildDone(theme)
                  else if (_stage == _ChangePinStage.recovery)
                    _buildRecovery(theme)
                  else ...<Widget>[
                    if (_stage == _ChangePinStage.newPin) ...<Widget>[
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<UnlockMethod>(
                          showSelectedIcon: false,
                          segments: const <ButtonSegment<UnlockMethod>>[
                            ButtonSegment<UnlockMethod>(
                              value: UnlockMethod.pin,
                              icon: Icon(Icons.password_rounded, size: 18),
                              label: Text('PIN'),
                            ),
                            ButtonSegment<UnlockMethod>(
                              value: UnlockMethod.pattern,
                              icon: Icon(Icons.grid_view_rounded, size: 18),
                              label: Text('Pattern'),
                            ),
                          ],
                          selected: <UnlockMethod>{_chosenMethod},
                          onSelectionChanged: (Set<UnlockMethod> selection) =>
                              _onMethodChanged(selection.first),
                        ),
                      ),
                      if (_chosenMethod == UnlockMethod.pin) ...<Widget>[
                        const SizedBox(height: 14),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: <Widget>[
                            Text(
                              'PIN length',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            for (final int length
                                in AppConstants.pinLengthOptions)
                              ChoiceChip(
                                label: Text('$length digits'),
                                selected: _pinLength == length,
                                onSelected: (bool selected) {
                                  if (!selected || _pinLength == length) return;
                                  setState(() {
                                    _pinLength = length;
                                    _entry = '';
                                    _newPin = '';
                                    _error = null;
                                  });
                                },
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),
                    ],
                    if (showPattern)
                      PatternLock(
                        key: ValueKey<String>(
                          'change-${_stage.name}-${_chosenMethod.name}',
                        ),
                        onCompleted: _onPattern,
                        enabled: !_busy,
                        error: _error != null,
                        maxWidth: 292,
                      )
                    else
                      PinDots(
                        length: _pinLength,
                        filled: _entry.length,
                        error: _error != null,
                      ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 20,
                      child: _error == null
                          ? null
                          : Text(
                              _error!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                    ),
                    const SizedBox(height: 10),
                    if (showPattern)
                      Text(
                        _error == null
                            ? 'Connect at least 4 dots'
                            : 'Try again',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: _error != null
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      PinKeypad(
                        onDigit: _onDigit,
                        onBackspace: _backspace,
                        enabled: !_busy,
                        maxWidth: 310,
                      ),
                    if (_stage == _ChangePinStage.verify) ...<Widget>[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => setState(() {
                          _stage = _ChangePinStage.recovery;
                          _error = null;
                        }),
                        child: Text(
                          verifyPattern
                              ? 'Forgot pattern? Use recovery code'
                              : 'Forgot PIN? Use recovery code',
                        ),
                      ),
                    ],
                  ],
                  if (showCredential) ...<Widget>[
                    const SizedBox(height: 22),
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 15,
                          color: AppColors.lightMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Your PIN or pattern is never stored as plain text.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecovery(ThemeData theme) {
    return Column(
      children: <Widget>[
        TextField(
          controller: _recoveryController,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            hintText: 'XXXX-XXXX-XXXX-XXXX',
            prefixIcon: Icon(Icons.key_rounded),
          ),
          onSubmitted: (_) => _verifyRecovery(),
        ),
        const SizedBox(height: 8),
        if (_error != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        const SizedBox(height: 14),
        FilledButton(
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
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => setState(() {
            _stage = _ChangePinStage.verify;
            _error = null;
          }),
          child: Text(
            _currentMethod == UnlockMethod.pattern
                ? 'Back to pattern entry'
                : 'Back to PIN entry',
          ),
        ),
      ],
    );
  }

  Widget _buildDone(ThemeData theme) {
    final String code = _recoveryCode ?? '';
    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? const Color(0xFF0E1A2F)
                : const Color(0xFF0E1A2F),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.blue.withValues(alpha: 0.35)),
          ),
          child: Column(
            children: <Widget>[
              Text(
                'NEW RECOVERY CODE',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white70,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              SelectableText(
                code,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.4,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Recovery code copied')),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy code'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF9ED0FF),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        OneUiCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          onTap: () => setState(() => _recoverySaved = !_recoverySaved),
          child: Row(
            children: <Widget>[
              Checkbox(
                value: _recoverySaved,
                onChanged: (bool? value) =>
                    setState(() => _recoverySaved = value ?? false),
              ),
              Expanded(
                child: Text(
                  'I saved my new recovery code',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _recoverySaved
              ? () => Navigator.of(context).pop(true)
              : null,
          child: const Text('Done'),
        ),
      ],
    );
  }
}
