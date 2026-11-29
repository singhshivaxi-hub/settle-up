import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../network/api_exception.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

Color hexColor(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(int.parse(h.length == 6 ? 'FF$h' : h, radix: 16));
}

/// Centers content and caps its width on large screens (web / tablet).
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = kContentMaxWidth});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.user, this.size = 40});
  final AppUser user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = hexColor(user.avatarColor);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: user.isGuest ? 0.35 : 1),
        shape: BoxShape.circle,
        border: user.isGuest ? Border.all(color: color, width: 1.5) : null,
      ),
      child: Text(
        user.initials,
        style: TextStyle(color: user.isGuest ? color : Colors.white, fontWeight: FontWeight.w600, fontSize: size * 0.38),
      ),
    );
  }
}

/// Overlapping row of avatars ("+3" when more).
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.users, this.size = 26, this.max = 4, this.total});
  final List<AppUser> users;
  final double size;
  final int max;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final shown = users.take(max).toList();
    final extra = (total ?? users.length) - shown.length;
    final overlap = size * 0.68;
    return SizedBox(
      height: size + 4,
      width: overlap * shown.length + size * 0.32 + (extra > 0 ? overlap : 0) + 4,
      child: Stack(children: [
        for (var i = 0; i < shown.length; i++)
          Positioned(
            left: i * overlap,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(color: context.colors.surface, shape: BoxShape.circle),
              child: MemberAvatar(user: shown[i], size: size),
            ),
          ),
        if (extra > 0)
          Positioned(
            left: shown.length * overlap,
            child: Container(
              width: size + 4,
              height: size + 4,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: context.colors.secondaryContainer, shape: BoxShape.circle, border: Border.all(color: context.colors.surface, width: 2)),
              child: Text('+$extra', style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w600, color: context.colors.onSecondaryContainer)),
            ),
          ),
      ]),
    );
  }
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, required this.category, this.size = 44});
  final Category category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = hexColor(category.color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(AppIcons.forCategory(category.icon), color: c, size: size * 0.55),
    );
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, this.size = 44, this.color});
  final IconData icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(icon, color: c, size: size * 0.55),
    );
  }
}

/// "you are owed ₹500" / "you owe ₹200" / "settled up" with semantic colours.
class BalanceText extends StatelessWidget {
  const BalanceText({super.key, required this.balances, this.compact = false, this.align = CrossAxisAlignment.end, this.subject});

  final List<Money> balances;
  final bool compact;
  final CrossAxisAlignment align;

  /// Optional third-person subject, e.g. "Priya" → "Priya owes you".
  final String? subject;

  @override
  Widget build(BuildContext context) {
    final nonZero = balances.where((b) => b.amountMinor != 0).toList();
    if (nonZero.isEmpty) {
      return Text('settled up', style: context.text.bodySmall?.copyWith(color: context.money.settled));
    }
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final b in nonZero) _line(context, b),
      ],
    );
  }

  Widget _line(BuildContext context, Money b) {
    final positive = b.amountMinor > 0;
    final color = positive ? context.money.owed : context.money.owe;
    final label = subject == null ? (positive ? 'you are owed' : 'you owe') : (positive ? '$subject owes you' : 'you owe $subject');
    final amount = MoneyFmt.format(b.amountMinor, b.currency);
    if (compact) {
      return Text(amount, style: context.text.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700));
    }
    return Column(crossAxisAlignment: align, mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: context.text.labelSmall?.copyWith(color: color)),
      Text(amount, style: context.text.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
    ]);
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Insets.xxl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(Insets.xl),
              decoration: BoxDecoration(color: context.colors.primaryContainer.withValues(alpha: 0.5), shape: BoxShape.circle),
              child: Icon(icon, size: 40, color: context.colors.primary),
            ),
            const SizedBox(height: Insets.lg),
            Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Insets.sm),
              Text(message!, style: context.text.bodyMedium?.copyWith(color: context.colors.onSurfaceVariant), textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: Insets.xl), action!],
          ]),
        ),
      );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: AppIcons.error,
        title: 'Something went wrong',
        message: ApiException.from(error).message,
        action: onRetry == null ? null : FilledButton.tonalIcon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: const Text('Try again')),
      );
}

/// Standard loading / error / data switch for AsyncValue.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.value, required this.builder, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        data: builder,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: onRetry),
      );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.padding});
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding ?? const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.sm),
        child: Row(children: [
          Expanded(
            child: Text(title.toUpperCase(),
                style: context.text.labelMedium?.copyWith(color: context.colors.primary, letterSpacing: 0.8, fontWeight: FontWeight.w700)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? context.colors.error : null,
  ));
}

void showError(BuildContext context, Object e) => showSnack(context, ApiException.from(e).message, error: true);

Future<bool> confirm(BuildContext context, {required String title, required String message, String confirmLabel = 'Delete', bool destructive = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: ctx.colors.error, foregroundColor: ctx.colors.onError) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// A rounded card with a list of tiles separated by dividers.
class GroupedCard extends StatelessWidget {
  const GroupedCard({super.key, required this.children, this.margin = const EdgeInsets.symmetric(horizontal: Insets.lg)});
  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Padding(
        padding: margin,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(indent: Insets.lg, endIndent: Insets.lg),
              children[i],
            ],
          ]),
        ),
      );
}

/// Pull-to-refresh wrapper that works with Riverpod providers.
class RefreshableList extends ConsumerWidget {
  const RefreshableList({super.key, required this.onRefresh, required this.children, this.padding});
  final Future<void> Function() onRefresh;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding ?? const EdgeInsets.only(bottom: 120),
          children: [ContentWidth(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))],
        ),
      );
}
