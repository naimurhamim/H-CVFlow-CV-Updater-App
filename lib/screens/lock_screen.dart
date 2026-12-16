import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/cloud_sync_provider.dart';
import '../services/auth_service.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_animations.dart';
import '../widgets/app_toast.dart';
import '../widgets/hcvflow_logo_mark.dart';
import '../widgets/mono_surface.dart';
import 'pin_setup_screen.dart';

/// Full-screen pure B&W monochrome PIN & Biometric Lock screen.
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.onAuthenticated,
  });

  final VoidCallback onAuthenticated;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  String _enteredPin = '';
  String _errorMessage = '';
  Timer? _lockoutTimer;
  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    final auth = context.read<AuthService>();
    if (auth.isLockedOut) {
      _startLockoutTimer();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (auth.biometricEnabled && auth.hasBiometrics && !auth.isLockedOut) {
        unawaited(_tryBiometric());
      }
    });
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  void _startLockoutTimer() {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final auth = context.read<AuthService>();
      if (!auth.isLockedOut) {
        _lockoutTimer?.cancel();
        setState(() => _errorMessage = '');
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _tryBiometric() async {
    final ok = await context.read<AuthService>().authenticateWithBiometrics();
    if (mounted && ok) {
      widget.onAuthenticated();
    }
  }

  void _onDigit(String digit) {
    final auth = context.read<AuthService>();
    if (auth.isLockedOut) {
      HapticFeedback.heavyImpact();
      return;
    }
    if (_enteredPin.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _enteredPin += digit;
      _errorMessage = '';
    });
    if (_enteredPin.length == 4) {
      unawaited(_verifyPin());
    }
  }

  void _onDelete() {
    if (_enteredPin.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _errorMessage = '';
    });
  }

  Future<void> _verifyPin() async {
    final auth = context.read<AuthService>();
    final ok = await auth.verifyPin(_enteredPin);
    if (!mounted) return;
    if (ok) {
      widget.onAuthenticated();
      return;
    }
    HapticFeedback.heavyImpact();
    _shakeController.forward(from: 0);
    if (auth.isLockedOut) {
      _startLockoutTimer();
    }
    setState(() {
      _enteredPin = '';
      if (auth.isLockedOut) {
        final secs = auth.remainingLockout.inSeconds;
        _errorMessage = 'Too many attempts. Try again in ${secs}s.';
      } else {
        final rem = AuthService.maxFailedAttempts - auth.failedAttempts;
        _errorMessage = 'Incorrect PIN ($rem attempts remaining)';
      }
    });
  }

  Future<void> _showForgotPinDialog() async {
    final auth = context.read<AuthService>();
    final sync = context.read<CloudSyncProvider>();
    final ansCtrl = TextEditingController();
    String? dialogErr;

    final resetConfirmed = await showAppAnimatedDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setD) {
            final m = ctx.mono;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Material(
                  color: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: MonoSurface(
                      borderRadius: AppRadius.lg,
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Recover Passcode',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (auth.hasRecoveryQuestion) ...[
                            MonoSurface(
                              subtle: true,
                              borderRadius: AppRadius.sm,
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                auth.recoveryQuestion!,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: ansCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Your Answer',
                              ),
                            ),
                            if (dialogErr != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                dialogErr!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: m.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: () {
                                if (auth.verifyRecoveryAnswer(ansCtrl.text)) {
                                  Navigator.of(ctx).pop(true);
                                } else {
                                  setD(() {
                                    dialogErr = 'Incorrect answer. Try again.';
                                  });
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Verify & Reset PIN'),
                            ),
                          ] else if (sync.isSignedIn) ...[
                            Text(
                              'No recovery question was set. Verify by signing in again as ${sync.profile!.email} to reset your PIN.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: m.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () async {
                                auth.suppressNextAutoLock();
                                final ok = await sync.signIn();
                                if (ctx.mounted && ok) {
                                  Navigator.of(ctx).pop(true);
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: m.primary,
                                foregroundColor: m.onPrimary,
                                elevation: 0,
                                shape: const StadiumBorder(),
                              ),
                              child: const Text('Verify with Google'),
                            ),
                          ] else ...[
                            Text(
                              'No recovery question or Gmail backup linked. You can still clear local app data to reset.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: m.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            style: TextButton.styleFrom(
                              foregroundColor: m.textSecondary,
                            ),
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    ansCtrl.dispose();

    if (resetConfirmed == true && mounted) {
      auth.unlock();
      await Navigator.of(context).push(
        SlidePageRoute<bool>(
          builder: (_) => const PinSetupScreen(
            mode: PinSetupMode.create,
            isReset: true,
          ),
        ),
      );
      if (mounted) {
        showAppToast(context, 'PIN reset ready', type: AppToastType.success);
        widget.onAuthenticated();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final auth = context.watch<AuthService>();
    final lockoutSec = auth.isLockedOut ? auth.remainingLockout.inSeconds : 0;

    return Scaffold(
      backgroundColor: m.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const HcvFlowLogoTile(size: 52),
                  const SizedBox(height: 14),
                  const Text(
                    'H-CVFlow Locked',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Enter your 4-digit passcode',
                    style: TextStyle(fontSize: 13, color: m.textSecondary),
                  ),
                  const SizedBox(height: 24),
                  AnimatedBuilder(
                    animation: _shakeController,
                    builder: (context, child) {
                      final dx =
                          math.sin(_shakeController.value * math.pi * 6) * 10;
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: child,
                      );
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 4; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            margin: const EdgeInsets.symmetric(horizontal: 9),
                            width: 15,
                            height: 15,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < _enteredPin.length
                                  ? m.primary
                                  : Colors.transparent,
                              border: Border.all(
                                color: i < _enteredPin.length
                                    ? m.primary
                                    : m.borderStrong,
                                width: 1.8,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 20,
                    child: Text(
                      auth.isLockedOut
                          ? 'Locked for ${lockoutSec}s'
                          : _errorMessage,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: m.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _MonoKeypad(
                    onDigit: _onDigit,
                    onBackspace: _onDelete,
                    showBiometric: auth.biometricEnabled && auth.hasBiometrics,
                    onBiometric: _tryBiometric,
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: _showForgotPinDialog,
                    style: TextButton.styleFrom(foregroundColor: m.textSecondary),
                    child: const Text(
                      'Forgot Passcode?',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonoKeypad extends StatelessWidget {
  const _MonoKeypad({
    required this.onDigit,
    required this.onBackspace,
    required this.showBiometric,
    required this.onBiometric,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool showBiometric;
  final VoidCallback onBiometric;

  @override
  Widget build(BuildContext context) {
    final rows = const [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];

    return Column(
      children: [
        for (final row in rows) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final d in row)
                _KeyButton(label: d, onTap: () => onDigit(d)),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            if (showBiometric)
              _IconKeyButton(
                icon: Icons.fingerprint_rounded,
                onTap: onBiometric,
              )
            else
              const SizedBox(width: 68, height: 68),
            _KeyButton(label: '0', onTap: () => onDigit('0')),
            _IconKeyButton(
              icon: Icons.backspace_outlined,
              onTap: onBackspace,
            ),
          ],
        ),
      ],
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return BouncyTap(
      onTap: onTap,
      child: Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          color: m.surface,
          shape: BoxShape.circle,
          border: Border.all(color: m.border),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: m.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _IconKeyButton extends StatelessWidget {
  const _IconKeyButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return BouncyTap(
      onTap: onTap,
      child: Container(
        width: 68,
        height: 68,
        decoration: BoxDecoration(
          color: m.surfaceSubtle,
          shape: BoxShape.circle,
          border: Border.all(color: m.border),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: m.textPrimary),
      ),
    );
  }
}
