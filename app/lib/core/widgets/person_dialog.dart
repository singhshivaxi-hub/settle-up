import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/app_theme.dart';

typedef NewPerson = ({String name, String? email, String? phone});

/// Asks for a name + optional email/phone. If the email/phone belongs to an existing
/// account they are linked; otherwise a guest is created (they can sign up later).
Future<NewPerson?> showAddPersonDialog(BuildContext context, {String title = 'Add a person'}) {
  return showDialog<NewPerson>(context: context, builder: (_) => _AddPersonDialog(title: title));
}

class _AddPersonDialog extends StatefulWidget {
  const _AddPersonDialog({required this.title});
  final String title;

  @override
  State<_AddPersonDialog> createState() => _AddPersonDialogState();
}

class _AddPersonDialogState extends State<_AddPersonDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final c = _contact.text.trim().replaceAll(' ', '');
    Navigator.pop<NewPerson>(context, (
      name: _name.text.trim(),
      email: c.contains('@') ? c.toLowerCase() : null,
      phone: c.isNotEmpty && !c.contains('@') ? c : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(AppIcons.friends)),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: Insets.md),
            TextFormField(
              controller: _contact,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email or phone (optional)', prefixIcon: Icon(AppIcons.email)),
              validator: (v) {
                final s = (v ?? '').trim().replaceAll(' ', '');
                if (s.isEmpty) return null;
                if (s.contains('@')) return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s) ? null : 'Invalid email';
                return RegExp(r'^\+?[0-9]{8,15}$').hasMatch(s) ? null : 'Invalid phone (use country code)';
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Insets.md),
            Row(children: [
              Icon(Icons.info_outline_rounded, size: 16, color: context.colors.onSurfaceVariant),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: Text(
                  "If they don't have an account yet they'll be added as a guest.",
                  style: context.text.bodySmall?.copyWith(color: context.colors.onSurfaceVariant),
                ),
              ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
