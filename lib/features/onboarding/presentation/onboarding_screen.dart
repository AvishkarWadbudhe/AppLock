import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/security/biometric_service.dart';
import '../../../core/security/pin_hasher.dart';
import '../../../core/security/secure_store.dart';
import '../../../core/security/self_lock_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/one_ui_card.dart';
import '../../../core/widgets/accessibility_guide.dart';
import '../../../core/widgets/pattern_lock.dart';
import '../../../core/widgets/permission_tile.dart';
import '../../../core/widgets/pin_dots.dart';
import '../../../core/widgets/pin_keypad.dart';
import '../../../providers/app_providers.dart';
import '../../../services/native_bridge/permission_status.dart';
import '../../settings/domain/app_settings.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with WidgetsBindingObserver {
  static const int _pageCount = 6;

  final PageController _pageController = PageController();
  int _page = 0;

  UnlockMethod _method = UnlockMethod.pin;
  int _pinLength = AppConstants.pinLength;
  String _pin = '';
  String? _firstPin;
  String? _firstPattern;
  bool _confirming = false;
  String? _pinError;

  String? _recoveryCode;
  bool _recoverySaved = false;

  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final bool available = await BiometricService.instance.isAvailable();
    if (mounted) setState(() => _biometricAvailable = available);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Refresh permission status after returning from Android Settings so the
    // onboarding page reflects a newly granted accessibility service.
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(permissionsProvider);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    setState(() => _page = page);
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleBack() {
    if (_page == 0) return;
    if (_page == 1 && _confirming) {
      setState(() {
        _confirming = false;
        _pin = '';
        _pinError = null;
        _firstPin = null;
        _firstPattern = null;
      });
      return;
    }
    _goTo(_page - 1);
  }

  void _setMethod(UnlockMethod method) {
    if (_method == method) return;
    setState(() {
      _method = method;
      _pin = '';
      _pinError = null;
      _firstPin = null;
      _firstPattern = null;
      _confirming = false;
    });
  }

  void _setPinLength(int length) {
    if (_pinLength == length) return;
    setState(() {
      _pinLength = length;
      _pin = '';
      _pinError = null;
      _firstPin = null;
      _confirming = false;
    });
  }

  Future<void> _storeCredential({String? pin, List<int>? pattern}) async {
    final String recovery = PinHasher.generateRecoveryCode();
    if (pin != null) {
      await SecureStore.instance.savePin(pin);
    } else if (pattern != null) {
      await SecureStore.instance.savePattern(pattern);
    }
    await SecureStore.instance.saveRecoveryCode(recovery);
    await ref
        .read(settingsControllerProvider.notifier)
        .setUnlockMethod(
          _method,
          pinLength: _method == UnlockMethod.pin ? _pinLength : null,
        );
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _pin = '';
      _pinError = null;
      _recoveryCode = recovery;
    });
    _goTo(2);
  }

  Future<void> _onPattern(List<int> pattern) async {
    if (_confirming) {
      if (pattern.join('-') != _firstPattern) {
        HapticFeedback.heavyImpact();
        setState(() => _pinError = 'Patterns did not match. Try again.');
        return;
      }
      await _storeCredential(pattern: pattern);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _firstPattern = pattern.join('-');
      _confirming = true;
      _pinError = null;
    });
  }

  Future<void> _onDigit(String digit) async {
    if (_method != UnlockMethod.pin) return;
    if (_pin.length >= _pinLength) return;
    setState(() {
      _pin += digit;
      _pinError = null;
    });
    if (_pin.length != _pinLength) return;

    final String entered = _pin;
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;

    if (!_confirming) {
      setState(() {
        _firstPin = entered;
        _pin = '';
        _confirming = true;
      });
      return;
    }

    if (entered != _firstPin) {
      HapticFeedback.heavyImpact();
      setState(() {
        _pin = '';
        _pinError = 'PINs did not match. Try again.';
      });
      return;
    }

    await _storeCredential(pin: entered);
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _enableBiometrics() async {
    final bool success = await BiometricService.instance.authenticate(
      reason: 'Enable biometric unlock for protected apps',
    );
    if (!mounted) return;
    if (success) {
      setState(() => _biometricEnabled = true);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Biometrics not enabled. You can continue with your PIN or pattern.',
        ),
      ),
    );
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    final SettingsController settings = ref.read(
      settingsControllerProvider.notifier,
    );
    if (_biometricEnabled) {
      await settings.setBiometricEnabled(true);
    }
    // Unlock the current session before onboarding completes so the gate does
    // not flash the lock screen on the very first open.
    SelfLockSession.instance.markUnlocked();
    await settings.completeOnboarding();
    if (!mounted) return;
    setState(() => _finishing = false);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 44,
                    child: _page > 0
                        ? IconButton(
                            onPressed: _handleBack,
                            icon: const Icon(Icons.arrow_back_ios_new_rounded),
                            iconSize: 19,
                            style: IconButton.styleFrom(
                              backgroundColor: theme
                                  .colorScheme
                                  .surfaceContainerHigh
                                  .withValues(alpha: 0.7),
                            ),
                          )
                        : null,
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        'App Lock',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    child: _page == 3 || _page == 4
                        ? TextButton(
                            onPressed: () => _goTo(_page + 1),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Skip'),
                          )
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: (_page + 1) / _pageCount,
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.surfaceContainerHigh
                      .withValues(alpha: 0.8),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: <Widget>[
                  _WelcomePage(onStart: () => _goTo(1)),
                  _buildPinPage(theme),
                  _buildRecoveryPage(theme),
                  _buildBiometricPage(theme),
                  _buildPermissionsPage(theme),
                  _buildDonePage(theme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinPage(ThemeData theme) {
    final bool pattern = _method == UnlockMethod.pattern;
    final String title = _confirming
        ? (pattern ? 'Confirm your pattern' : 'Confirm your PIN')
        : (pattern ? 'Draw a pattern' : 'Create a PIN');
    final String subtitle = _confirming
        ? (pattern
              ? 'Draw the same pattern once more to confirm.'
              : 'Enter the same $_pinLength digits once more to confirm.')
        : (pattern
              ? 'Connect at least 4 dots. You will draw this pattern to unlock protected apps.'
              : 'Choose a $_pinLength-digit PIN. You will use it to unlock protected apps.');

    return _OnboardingPage(
      title: title,
      subtitle: subtitle,
      footer: Column(
        children: <Widget>[
          if (_pinError != null) ...<Widget>[
            Text(
              _pinError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: null,
            child: Text(
              _confirming
                  ? (pattern ? 'Confirm pattern' : 'Confirm PIN')
                  : (pattern ? 'Draw pattern' : 'Choose PIN'),
              style: const TextStyle(color: Colors.white70),
            ),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 8),
          if (!_confirming) ...<Widget>[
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
                selected: <UnlockMethod>{_method},
                onSelectionChanged: (Set<UnlockMethod> selection) =>
                    _setMethod(selection.first),
              ),
            ),
            if (!pattern) ...<Widget>[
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
                  for (final int length in AppConstants.pinLengthOptions)
                    ChoiceChip(
                      label: Text('$length digits'),
                      selected: _pinLength == length,
                      onSelected: (_) => _setPinLength(length),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 22),
          ],
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _confirming ? Icons.verified_user_rounded : _method.icon,
              size: 36,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          if (pattern) ...<Widget>[
            PatternLock(
              key: ValueKey<bool>(_confirming),
              onCompleted: _onPattern,
              error: _pinError != null,
              maxWidth: 290,
            ),
            const SizedBox(height: 10),
            Text(
              _pinError == null ? 'Connect at least 4 dots' : 'Try again',
              style: theme.textTheme.bodySmall?.copyWith(
                color: _pinError != null
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ] else ...<Widget>[
            PinDots(
              length: _pinLength,
              filled: _pin.length,
              error: _pinError != null,
            ),
            const SizedBox(height: 26),
            PinKeypad(
              onDigit: _onDigit,
              onBackspace: _backspace,
              maxWidth: 310,
            ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildRecoveryPage(ThemeData theme) {
    final String code = _recoveryCode ?? '';

    return _OnboardingPage(
      title: 'Save your recovery code',
      subtitle: 'This is the only way to reset your PIN or pattern if you forget it. Keep it somewhere safe and offline.',
      footer: Column(
        children: <Widget>[
          OneUiCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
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
                    'I saved my recovery code',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _recoverySaved ? () => _goTo(3) : null,
            child: const Text('Continue'),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFF0E1A2F), Color(0xFF07101F)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.blue.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      Icons.key_rounded,
                      color: AppColors.blue.withValues(alpha: 0.9),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'RECOVERY CODE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white70,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SelectableText(
                  code,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Recovery code copied')),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  label: const Text('Copy code'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppColors.warning,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'If you lose both your unlock method and recovery code, you will need to clear app data. Your protected apps and settings would be reset.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBiometricPage(ThemeData theme) {
    return _OnboardingPage(
      title: 'Unlock faster',
      subtitle: 'Use your fingerprint or face to unlock protected apps. Your PIN or pattern always works as a backup.',
      footer: Column(
        children: <Widget>[
          if (!_biometricAvailable)
            FilledButton(
              onPressed: () => _goTo(4),
              child: const Text('Continue'),
            )
          else if (_biometricEnabled)
            FilledButton.icon(
              onPressed: () => _goTo(4),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('Continue'),
            )
          else ...<Widget>[
            FilledButton.icon(
              onPressed: _enableBiometrics,
              icon: const Icon(Icons.fingerprint_rounded),
              label: const Text('Enable biometrics'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _goTo(4),
              child: const Text('Not now'),
            ),
          ],
        ],
      ),
      child: Column(
        children: <Widget>[
          Container(
            height: 190,
            width: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[
                  AppColors.blue.withValues(alpha: 0.22),
                  AppColors.blue.withValues(alpha: 0.02),
                ],
              ),
            ),
            child: Icon(
              Icons.fingerprint_rounded,
              size: 92,
              color: AppColors.blue.withValues(
                alpha: _biometricAvailable ? 1 : 0.35,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _biometricAvailable
                ? 'Biometric unlock is ready'
                : 'Biometrics are unavailable',
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _biometricAvailable
                ? 'Android will confirm your identity before enabling this feature.'
                : 'You can still use your PIN or pattern to unlock protected apps.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (_biometricEnabled) ...<Widget>[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Text(
                'Biometrics enabled',
                style: TextStyle(
                  color: AppColors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPermissionsPage(ThemeData theme) {
    final PermissionStatus status =
        ref.watch(permissionsProvider).asData?.value ??
        const PermissionStatus(
          usageAccess: false,
          accessibility: false,
          batteryOptimization: false,
        );
    final bool native = ref.read(nativeBridgeProvider).isAndroid;

    return _OnboardingPage(
      title: 'Enable protection',
      subtitle: 'App Lock uses Android accessibility to notice when a protected app opens. Everything stays on your device.',
      footer: Column(
        children: <Widget>[
          if (!status.accessibility)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 17,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Accessibility is required. If the switch is greyed out, '
                      'use the guide below.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          FilledButton(
            onPressed: () => _goTo(5),
            child: const Text('Continue'),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => ref.invalidate(permissionsProvider),
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('Refresh status'),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          PermissionTile(
            compact: true,
            icon: Icons.accessibility_new_rounded,
            title: 'Accessibility',
            description: '',
            granted: status.accessibility,
            required: true,
            onTap: () =>
                ref.read(nativeBridgeProvider).openAccessibilitySettings(),
          ),
          const SizedBox(height: 10),
          PermissionTile(
            compact: true,
            icon: Icons.query_stats_rounded,
            title: 'Usage access',
            description: '',
            granted: status.usageAccess,
            onTap: () =>
                ref.read(nativeBridgeProvider).openUsageAccessSettings(),
          ),
          const SizedBox(height: 10),
          PermissionTile(
            compact: true,
            icon: Icons.battery_saver_rounded,
            title: 'Battery optimization',
            description: '',
            granted: status.batteryOptimization,
            onTap: () => ref
                .read(nativeBridgeProvider)
                .requestBatteryOptimizationExemption(),
          ),
          if (native && !status.accessibility) ...<Widget>[
            const SizedBox(height: 16),
            AccessibilitySetupGuide(
              onOpenAppInfo: () =>
                  ref.read(nativeBridgeProvider).openAppSettings(),
              onRefresh: () => ref.invalidate(permissionsProvider),
            ),
          ],
          const SizedBox(height: 20),
          OneUiCard(
            color: theme.colorScheme.primary.withValues(alpha: 0.07),
            border: Border.all(
              color: theme.colorScheme.primary.withValues(alpha: 0.15),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.privacy_tip_rounded,
                  size: 22,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    native
                        ? 'We never collect your data. The accessibility service only compares the foreground package name with your protected list.'
                        : 'Desktop preview: native permissions are simulated. Install the app on Android to enable the real lock engine.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDonePage(ThemeData theme) {
    return _OnboardingPage(
      title: 'You are protected',
      subtitle: 'Lock your first apps from the Apps tab. Your unlock method and recovery code are securely stored on this device.',
      footer: FilledButton.icon(
        onPressed: _finishing ? null : _finish,
        icon: _finishing
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.shield_rounded),
        label: Text(_finishing ? 'Preparing...' : 'Start protecting apps'),
      ),
      child: Column(
        children: <Widget>[
          Container(
            height: 170,
            width: 170,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: <Color>[
                  AppColors.success.withValues(alpha: 0.24),
                  AppColors.success.withValues(alpha: 0.02),
                ],
              ),
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              size: 84,
              color: AppColors.success,
            ),
          ),
          const SizedBox(height: 12),
          _SummaryRow(
            icon: _method.icon,
            label: _method == UnlockMethod.pattern
                ? 'Pattern created'
                : 'PIN created',
            detail: 'Used for every unlock',
          ),
          _SummaryRow(
            icon: Icons.fingerprint_rounded,
            label: _biometricEnabled
                ? 'Biometrics on'
                : '${_method.label} only',
            detail: _biometricEnabled
                ? 'Fingerprint or face unlock'
                : 'Enable later in Settings',
          ),
          _SummaryRow(
            icon: Icons.key_rounded,
            label: 'Recovery code saved',
            detail: 'Keep it somewhere safe',
          ),
          _SummaryRow(
            icon: Icons.shield_rounded,
            label: 'Monitoring',
            detail: 'Controlled by Accessibility',
            last: true,
          ),
        ],
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.footer,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.headlineLarge),
                const SizedBox(height: 10),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 26),
                child,
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: footer,
        ),
      ],
    );
  }
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 10),
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: AppColors.shieldGradient,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: AppColors.blue.withValues(alpha: 0.35),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.shield_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  'Your apps.\nYour eyes only.',
                  style: theme.textTheme.displaySmall?.copyWith(height: 1.02),
                ),
                const SizedBox(height: 14),
                Text(
                  AppConstants.appTagline,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 30),
                _FeatureRow(
                  icon: Icons.lock_rounded,
                  title: 'Protect any app',
                  description: 'Lock messaging, banking, photos, and anything else with a PIN, pattern, or biometrics.',
                ),
                _FeatureRow(
                  icon: Icons.visibility_off_rounded,
                  title: 'Private by design',
                  description: 'Foreground detection happens entirely on your device. No accounts, no cloud.',
                ),
                _FeatureRow(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Smart automation',
                  description: 'Schedules, trusted devices, and security profiles adapt protection to your day.',
                ),
                _FeatureRow(
                  icon: Icons.bolt_rounded,
                  title: 'One UI inspired',
                  description: 'A clean, rounded interface designed to feel at home on Samsung devices.',
                  last: true,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            children: <Widget>[
              FilledButton(
                onPressed: onStart,
                child: const Text('Get started'),
              ),
              const SizedBox(height: 10),
              Text(
                'Setup takes about a minute',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.description,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: theme.colorScheme.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.detail,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      margin: EdgeInsets.only(bottom: last ? 0 : 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: AppColors.success),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: AppColors.success,
          ),
        ],
      ),
    );
  }
}
