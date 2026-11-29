import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'auth_widgets.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const BrandMark(size: 88),
            const SizedBox(height: Insets.xl),
            Text('Settle Up', style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: Insets.xl),
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6)),
          ]),
        ),
      );
}
