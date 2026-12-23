import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// How many things wait behind a row, on the accent (Settings › Library data
/// and its row on Settings).
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final accents = AccentColors.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: accents.accent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          '$count',
          style: Theme.of(context).textTheme.labelLarge!.copyWith(
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
            color: accents.onAccent,
          ),
        ),
      ),
    );
  }
}
