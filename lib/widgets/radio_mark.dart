import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'row_ink_well.dart';

/// A choice in a sheet that closes on a pick: the label and the round mark,
/// with a hairline under it (a season's status, an entry's status).
class RadioRow extends StatelessWidget {
  const RadioRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: RowInkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: LibraryColors.of(context).divider),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(fontSize: 16, fontWeight: FontWeight.w500),
                ),
              ),
              RadioMark(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round selection mark in sort and option lists (Library › Sort menu).
class RadioMark extends StatelessWidget {
  const RadioMark({super.key, required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final accent = AccentColors.of(context).accent;
    final colors = LibraryColors.of(context);
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? accent : colors.placeholder,
          width: 2,
        ),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}
