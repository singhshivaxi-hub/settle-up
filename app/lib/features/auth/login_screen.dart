import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import 'auth_widgets.dart';
import 'session.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(sessionProvider.notifier).login(_email.text.trim(), _password.text);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _fillDemo() {
    _email.text = 'aarav@demo.dev';
    _password.text = 'password123';
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Split bills, track balances and settle up with friends.',
      children: [
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(AppIcons.email)),
                validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
              ),
              const SizedBox(height: Insets.md),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(AppIcons.lock),
                  suffixIcon: IconButton(
                    icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
              ),
              const SizedBox(height: Insets.xl),
              LoadingButton(label: 'Log in', loading: _loading, onPressed: _submit),
            ]),
          ),
        ),
        const OrDivider(),
        OutlinedButton.icon(
          onPressed: () => context.push('/phone'),
          icon: const Icon(AppIcons.phone),
          label: const Text('Continue with phone (OTP)'),
        ),
        const SizedBox(height: Insets.lg),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('New here?', style: context.text.bodyMedium),
          TextButton(onPressed: () => context.push('/register'), child: const Text('Create an account')),
        ]),
        const SizedBox(height: Insets.xl),
        Card(
          child: ListTile(
            leading: const Icon(Icons.science_rounded),
            title: const Text('Use demo account'),
            subtitle: Text('aarav@demo.dev · password123\nServer: ${Env.serverUrl}'),
            isThreeLine: true,
            onTap: _fillDemo,
          ),
        ),
      ],
    );
  }
}
