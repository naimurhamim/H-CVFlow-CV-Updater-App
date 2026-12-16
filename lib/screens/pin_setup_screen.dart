import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../theme/mono_tokens.dart';
import '../widgets/app_toast.dart';
import '../widgets/mono_surface.dart';
import '../widgets/receipt_form_widgets.dart';

enum PinSetupMode {
  create,
  change,
  verifyToDisable,
  recoveryOnly,
}

/// Pure B&W Monochrome PIN creation, change, disable-verification, and recovery setup screen.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({
    super.key,
    this.mode = PinSetupMode.create,
    this.isReset = false,
  });

  final PinSetupMode mode;
  final bool isReset;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  static const _customOption = '__custom__';

  final _customQCtrl = TextEditingController();
  final _answerCtrl = TextEditingController();

  String _currentPinCheck = '';
  String _pin = '';
  String _confirmPin = '';
  bool _verifiedCurrent = false;
  bool _isConfirming = false;
  bool _isSettingRecovery = false;
  bool _saving = false;
  String _errorMessage = '';
  String _selectedQ = AuthService.presetRecoveryQuestions.first;
  String _recoveryError = '';

  @override
  void initState() {
    super.initState();
    _verifiedCurrent =
        widget.mode == PinSetupMode.create || widget.mode == PinSetupMode.recoveryOnly;
    _isSettingRecovery = widget.mode == PinSetupMode.recoveryOnly;
  }

  @override
  void dispose() {
    _customQCtrl.dispose();
    _answerCtrl.dispose();
    super.dispose();
  }

  Future<void> _onDigit(String digit) async {
    if (_saving || _isSettingRecovery) return;
    HapticFeedback.lightImpact();

    if (!_verifiedCurrent) {
      if (_currentPinCheck.length >= 4) return;
      setState(() {
        _errorMessage = '';
        _currentPinCheck += digit;
      });
      if (_currentPinCheck.length == 4) {
        final auth = context.read<AuthService>();
        final ok = await auth.verifyPinForAction(_currentPinCheck);
        if (!mounted) return;
        if (!ok) {
          HapticFeedback.heavyImpact();
          setState(() {
            _currentPinCheck = '';
            _errorMessage = auth.isLockedOut
                ? 'Locked for ${auth.remainingLockout.inSeconds}s'
                : 'Incorrect current PIN';
          });
          return;
        }
        if (widget.mode == PinSetupMode.verifyToDisable) {
          await auth.disablePin();
          if (mounted) {
            showAppToast(context, 'Passcode lock disabled');
            Navigator.of(context).pop(true);
          }
          return;
        }
        setState(() => _verifiedCurrent = true);
      }
      return;
    }

    final current = _isConfirming ? _confirmPin : _pin;
    if (current.length >= 4) return;
    setState(() {
      _errorMessage = '';
      if (_isConfirming) {
        _confirmPin += digit;
      } else {
        _pin += digit;
      }
    });

    final updated = _isConfirming ? _confirmPin : _pin;
    if (updated.length == 4) {
      if (!_isConfirming) {
        setState(() => _isConfirming = true);
      } else {
        unawaited(_finalizePin());
      }
    }
  }

  void _onDelete() {
    if (_saving || _isSettingRecovery) return;
    HapticFeedback.lightImpact();
    setState(() {
      _errorMessage = '';
      if (!_verifiedCurrent) {
        if (_currentPinCheck.isNotEmpty) {
          _currentPinCheck =
              _currentPinCheck.substring(0, _currentPinCheck.length - 1);
        }
        return;
      }
      if (_isConfirming) {
        if (_confirmPin.isNotEmpty) {
          _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        } else {
          _isConfirming = false;
          _pin = '';
        }
      } else if (_pin.isNotEmpty) {
        _pin = _pin.substring(0, _pin.length - 1);
      }
    });
  }

  Future<void> _finalizePin() async {
    if (_pin != _confirmPin) {
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = "PINs don't match. Try again.";
        _pin = '';
        _confirmPin = '';
        _isConfirming = false;
      });
      return;
    }

    final auth = context.read<AuthService>();
    if (!auth.hasRecoveryQuestion) {
      setState(() {
        _isSettingRecovery = true;
        _recoveryError = '';
      });
      return;
    }

    await _savePinOnly();
  }

  Future<void> _savePinOnly() async {
    if (_saving) return;
    setState(() => _saving = true);
    await context.read<AuthService>().setPin(_pin, markAuthenticated: true);
    if (!mounted) return;
    showAppToast(
      context,
      widget.isReset ? 'Passcode reset!' : 'Passcode enabled!',
      type: AppToastType.success,
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _saveWithRecovery() async {
    if (_saving) return;
    final q = _selectedQ == _customOption
        ? _customQCtrl.text.trim()
        : _selectedQ;
    final a = _answerCtrl.text.trim();
    if (q.isEmpty) {
      setState(() => _recoveryError = 'Enter a recovery question.');
      return;
    }
    if (a.length < 2) {
      setState(() => _recoveryError = 'Answer must be at least 2 characters.');
      return;
    }

    setState(() => _saving = true);
    final auth = context.read<AuthService>();
    if (widget.mode == PinSetupMode.recoveryOnly) {
      await auth.setRecoveryQuestion(question: q, answer: a);
    } else {
      await auth.setPin(
        _pin,
        recoveryQuestion: q,
        recoveryAnswer: a,
        markAuthenticated: true,
      );
    }
    if (!mounted) return;
    showAppToast(
      context,
      widget.mode == PinSetupMode.recoveryOnly
          ? 'Recovery question updated'
          : 'Passcode & recovery saved',
      type: AppToastType.success,
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    final activeLen = !_verifiedCurrent
        ? _currentPinCheck.length
        : (_isConfirming ? _confirmPin.length : _pin.length);

    final heading = switch (widget.mode) {
      PinSetupMode.verifyToDisable => 'Verify Current Passcode',
      PinSetupMode.recoveryOnly => 'Security Recovery Question',
      PinSetupMode.change when !_verifiedCurrent => 'Enter Current Passcode',
      _ => _isSettingRecovery
          ? 'Set Recovery Question'
          : _isConfirming
              ? 'Confirm New Passcode'
              : 'Create 4-Digit Passcode',
    };

    return Scaffold(
      backgroundColor: m.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                ReceiptHeaderBar(
                  title: heading,
                  subtitle: 'Synced encrypted hash with Google Drive',
                ),
                Expanded(
                  child: _isSettingRecovery
                      ? _buildRecoveryForm(m)
                      : _buildPinPad(m, activeLen),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinPad(MonoTokens m, int filled) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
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
                  color: i < filled ? m.primary : Colors.transparent,
                  border: Border.all(
                    color: i < filled ? m.primary : m.borderStrong,
                    width: 1.8,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 20,
          child: Text(
            _errorMessage,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: m.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ]) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final d in row)
                _SetupKey(label: d, onTap: () => unawaited(_onDigit(d))),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            const SizedBox(width: 66, height: 66),
            _SetupKey(label: '0', onTap: () => unawaited(_onDigit('0'))),
            BouncyTap(
              onTap: _onDelete,
              child: Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: m.surfaceSubtle,
                  shape: BoxShape.circle,
                  border: Border.all(color: m.border),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.backspace_outlined,
                    size: 20, color: m.textPrimary),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecoveryForm(MonoTokens m) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        MonoSurface(
          padding: const EdgeInsets.all(16),
          borderRadius: AppRadius.lg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Used if you forget your passcode offline.',
                style: TextStyle(fontSize: 12.5, color: m.textSecondary),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedQ,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Recovery Question',
                ),
                items: [
                  for (final q in AuthService.presetRecoveryQuestions)
                    DropdownMenuItem(value: q, child: Text(q)),
                  const DropdownMenuItem(
                    value: _customOption,
                    child: Text('Write custom question...'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _selectedQ = v);
                },
              ),
              if (_selectedQ == _customOption) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customQCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Custom Question',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _answerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Secret Answer (case-insensitive)',
                ),
              ),
              if (_recoveryError.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _recoveryError,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: m.textPrimary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _saving ? null : _saveWithRecovery,
                style: ElevatedButton.styleFrom(
                  backgroundColor: m.primary,
                  foregroundColor: m.onPrimary,
                  elevation: 0,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                child: const Text('Save Passcode & Recovery'),
              ),
              if (widget.mode != PinSetupMode.recoveryOnly) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _saving ? null : _savePinOnly,
                  style: TextButton.styleFrom(foregroundColor: m.textSecondary),
                  child: const Text('Skip Recovery Question'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SetupKey extends StatelessWidget {
  const _SetupKey({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.mono;
    return BouncyTap(
      onTap: onTap,
      child: Container(
        width: 66,
        height: 66,
        decoration: BoxDecoration(
          color: m.surface,
          shape: BoxShape.circle,
          border: Border.all(color: m.border),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: m.textPrimary,
          ),
        ),
      ),
    );
  }
}
