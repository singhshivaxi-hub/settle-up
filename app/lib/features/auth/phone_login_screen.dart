import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/providers.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import 'auth_widgets.dart';
import 'session.dart';

/// Phone + OTP sign-in. In local mode the OTP is printed in the server console
/// (and auto-filled here, since the dev server returns it).
class PhoneLoginScreen extends ConsumerStatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  ConsumerState<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends ConsumerState<PhoneLoginScreen> {
  final _phone = TextEditingController(text: '+91');
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _codeSent = false;
  bool _needsName = false;
  bool _loading = false;
  String? _devCode;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  String get _phoneValue => _phone.text.replaceAll(RegExp(r'[\s-]'), '');

  Future<void> _requestCode() async {
    if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(_phoneValue)) {
      showSnack(context, 'Enter a valid phone number with country code', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await ref.read(authRepositoryProvider).requestOtp(_phoneValue);
      setState(() {
        _codeSent = true;
        _needsName = r['isNewUser'] == true;
        _devCode = r['devCode'] as String?;
        if (_devCode != null) _code.text = _devCode!;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verify() async {
    if (_code.text.trim().length != 6) {
      showSnack(context, 'Enter the 6-digit code', error: true);
      return;
    }
    if (_needsName && _name.text.trim().isEmpty) {
      showSnack(context, 'Tell us your name to create the account', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(sessionProvider.notifier).verifyOtp(
            phone: _phoneValue,
            code: _code.text.trim(),
            name: _needsName ? _name.text.trim() : null,
          );
    } catch (e) {
      final err = ApiException.from(e);
      if (err.code == 'NAME_REQUIRED') {
        setState(() => _needsName = true);
      } else if (mounted) {
        showError(context, err);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: true,
      title: _codeSent ? 'Enter the code' : 'Continue with phone',
      subtitle: _codeSent ? 'We sent a 6-digit code to $_phoneValue' : "We'll send you a one-time code.",
      children: [
        TextField(
          controller: _phone,
          enabled: !_codeSent,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone number', prefixIcon: Icon(AppIcons.phone), hintText: '+91 98765 43210'),
        ),
        if (_codeSent) ...[
          const SizedBox(height: Insets.md),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofocus: _devCode == null,
            style: context.text.titleLarge?.copyWith(letterSpacing: 8),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(labelText: 'One-time code', counterText: ''),
          ),
          if (_devCode != null)
            Padding(
              padding: const EdgeInsets.only(top: Insets.xs),
              child: Text('Dev mode: code auto-filled (also printed in the server console)',
                  style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
            ),
          if (_needsName) ...[
            const SizedBox(height: Insets.md),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(AppIcons.friends), helperText: 'New here – this creates your account'),
            ),
          ],
        ],
        const SizedBox(height: Insets.xl),
        LoadingButton(
          label: _codeSent ? 'Verify & continue' : 'Send code',
          loading: _loading,
          onPressed: _codeSent ? _verify : _requestCode,
        ),
        if (_codeSent)
          TextButton(
            onPressed: _loading
                ? null
                : () => setState(() {
                      _codeSent = false;
                      _code.clear();
                    }),
            child: const Text('Change number'),
          ),
      ],
    );
  }
}
