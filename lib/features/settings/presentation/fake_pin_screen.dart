import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/secure_store.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/pin_dots.dart';
import '../../../core/widgets/pin_keypad.dart';
import '../../../providers/app_providers.dart';

enum _FakePinStage { create, confirm }

class FakePinScreen extends ConsumerStatefulWidget {
  const FakePinScreen({super.key});

  @override
  ConsumerState<FakePinScreen> createState() => _FakePinScreenState();
}

class _FakePinScreenState extends ConsumerState<FakePinScreen> {
  _FakePinStage _stage = _FakePinStage.create;
  late int _pinLength;
  String _entry = '';
  String _firstPin = '';
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The decoy PIN must use the same length as the real PIN because the lock
    // screen submits automatically at that length.
    _pinLength = ref.read(settingsControllerProvider).pinLength;
  }

  Future<void> _onDigit(String digit) async {
    if (_busy || _entry.length >= _pinLength) return;
    setState(() {
      _entry += digit;
      _error = null;
    });
    if (_entry.length < _pinLength) return;

    final String entered = _entry;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 160));
    if (!mounted) return;

    if (_stage == _FakePinStage.create) {
      final bool sameAsReal = await SecureStore.instance.verifyPin(entered);
      if (!mounted) return;
      if (sameAsReal) {
        HapticFeedback.heavyImpact();
        setState(() {
          _busy = false;
          _entry = '';
          _error = 'Choose a different PIN from your real PIN.';
        });
        return;
      }
      setState(() {
        _firstPin = entered;
        _entry = '';
        _stage = _FakePinStage.confirm;
        _busy = false;
      });
      return;
    }

    if (entered != _firstPin) {
      HapticFeedback.heavyImpact();
      setState(() {
        _entry = '';
        _busy = false;
        _error = 'PINs did not match. Try again.';
      });
      return;
    }

    await SecureStore.instance.saveFakePin(entered);
    await ref.read(settingsControllerProvider.notifier).setFakePinEnabled(true);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(true);
  }

  void _backspace() {
    if (_entry.isEmpty) return;
    setState(() => _entry = _entry.substring(0, _entry.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool confirming = _stage == _FakePinStage.confirm;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
        ),
        title: const Text('Decoy PIN'),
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
                      color: AppColors.violet.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.visibility_off_rounded,
                      color: AppColors.violet,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    confirming ? 'Confirm decoy PIN' : 'Set a decoy PIN',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    confirming ? 'Enter the decoy PIN again to confirm it.' : 'This PIN looks like a real unlock, but opens a harmless calculator instead.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  OneUiCard(
                    padding: const EdgeInsets.all(14),
                    color: AppColors.violet.withValues(alpha: 0.08),
                    border: Border.all(
                      color: AppColors.violet.withValues(alpha: 0.2),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Icon(
                          Icons.calculate_rounded,
                          color: AppColors.violet,
                          size: 21,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            'Entering this PIN on the lock screen opens a working calculator and logs an intruder attempt. The protected app remains locked.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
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
                  const SizedBox(height: 12),
                  PinKeypad(
                    onDigit: _onDigit,
                    onBackspace: _backspace,
                    enabled: !_busy,
                    maxWidth: 310,
                  ),
                  if (confirming) ...<Widget>[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => setState(() {
                        _stage = _FakePinStage.create;
                        _entry = '';
                        _firstPin = '';
                        _error = null;
                      }),
                      child: const Text('Start over'),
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
}
