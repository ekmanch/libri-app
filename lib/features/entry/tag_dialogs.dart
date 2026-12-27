import 'package:material_ui/material_ui.dart';

import '../../data/models/media_type.dart';
import '../../data/models/library.dart';
import '../../data/models/tag_category.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/chips.dart';
import '../../widgets/labels.dart';

enum SimilarTagChoice { useExisting, createAnyway }

/// The typed tag is close to one that exists (Add / edit entry › New tag: a
/// similar one exists). Null means cancel.
Future<SimilarTagChoice?> showSimilarTagDialog(
  BuildContext context, {
  required String typed,
  required String existing,
  required int usedBy,
}) {
  return showAppDialog<SimilarTagChoice>(
    context,
    builder: (context) {
      final theme = Theme.of(context);
      final colors = LibraryColors.of(context);
      final strong = theme.textTheme.bodyMedium!.copyWith(
        fontWeight: FontWeight.w700,
      );
      return AppDialog(
        title: 'A similar tag exists',
        content: Text.rich(
          TextSpan(
            style: theme.textTheme.bodyMedium!.copyWith(color: colors.soft),
            children: [
              const TextSpan(text: 'You typed '),
              TextSpan(text: '#$typed', style: strong),
              const TextSpan(text: '. Your library already has '),
              TextSpan(text: '#$existing', style: strong),
              TextSpan(
                text: ', used on $usedBy ${usedBy == 1 ? 'entry' : 'entries'}.',
              ),
            ],
          ),
        ),
        note: 'Using the existing tag keeps your filters in one place.',
        actionsLayout: DialogActionsLayout.column,
        actions: [
          AppButton(
            label: 'Use #$existing',
            onPressed: () =>
                Navigator.pop(context, SimilarTagChoice.useExisting),
          ),
          AppButton(
            label: 'Create #$typed anyway',
            kind: AppButtonKind.outline,
            onPressed: () =>
                Navigator.pop(context, SimilarTagChoice.createAnyway),
          ),
          AppButton(
            label: 'Cancel',
            kind: AppButtonKind.text,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    },
  );
}

/// The category chips in Add / edit entry › New tag: confirm and pick a
/// category, in order, for an entry of [type]: Streaming only for movies and
/// shows, Composers only for music and only while that optional category
/// is active ([composers], `Library.composersActive`).
List<TagCategory> newTagCategories(MediaType type, {required bool composers}) =>
    [
      for (final c in TagCategory.shown(composers: composers))
        if (c.usedFor(type)) c,
    ];

/// "Genres", "Directors and Actors", "Genres, Game genres and Music genres".
String _categoryList(Iterable<TagCategory> categories) {
  final labels = [for (final c in categories) c.label];
  if (labels.length < 2) return labels.join();
  return '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
}

/// Confirms a new tag and picks its categories (Add / edit entry › New tag:
/// confirm and pick a category): one or several, any of them together
/// except Season, which stands alone (owner's decision, 2026-12-20):
/// tapping Season starts over with it, and tapping another category while
/// Season is picked starts over with that one ([TagCategory.tapped]). The
/// chips are the categories an entry of [type] can use
/// ([newTagCategories]; [composers] is whether the optional Composers
/// category is active). Null means cancel.
Future<List<TagCategory>?> showNewTagDialog(
  BuildContext context, {
  required String name,
  required MediaType type,
  required bool composers,
  Set<TagCategory> initial = const {TagCategory.genre},
}) {
  return showAppDialog<List<TagCategory>>(
    context,
    builder: (context) => _NewTagDialog(
      name: name,
      type: type,
      composers: composers,
      initial: initial,
    ),
  );
}

class _NewTagDialog extends StatefulWidget {
  const _NewTagDialog({
    required this.name,
    required this.type,
    required this.composers,
    required this.initial,
  });

  final String name;
  final MediaType type;
  final bool composers;
  final Set<TagCategory> initial;

  @override
  State<_NewTagDialog> createState() => _NewTagDialogState();
}

class _NewTagDialogState extends State<_NewTagDialog> {
  late Set<TagCategory> _picked = widget.initial;

  void _tap(TagCategory category) =>
      setState(() => _picked = TagCategory.tapped(_picked, category));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = LibraryColors.of(context);
    final picked = [
      for (final c in TagCategory.values)
        if (_picked.contains(c)) c,
    ];
    return AppDialog(
      title: 'Create a new tag?',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              style: theme.textTheme.bodyMedium!.copyWith(color: colors.soft),
              children: [
                TextSpan(
                  text: '#${widget.name}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' is not in your tag list yet.'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('CATEGORIES', style: theme.textTheme.labelSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in newTagCategories(
                widget.type,
                composers: widget.composers,
              ))
                // A category that cannot join the picked ones (Season, or
                // any other while Season is picked) is dimmed: tapping it
                // starts over.
                Opacity(
                  opacity: _startsOver(_picked, category) ? 0.4 : 1,
                  child: PillChip(
                    label: category.label,
                    selected: _picked.contains(category),
                    style: PillChipStyle.accent,
                    horizontalPadding: 13,
                    onTap: () => _tap(category),
                  ),
                ),
            ],
          ),
        ],
      ),
      note: picked.isEmpty
          ? 'Pick at least one category.'
          : 'A tag can be in several categories; only Season stands alone. '
                'It will be added to your tag list under '
                '${_categoryList(picked)}.',
      actions: [
        AppButton(
          label: 'Cancel',
          kind: AppButtonKind.outline,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Create tag',
          onPressed: picked.isEmpty
              ? null
              : () => Navigator.pop(context, picked),
        ),
      ],
    );
  }
}

/// Edits the categories of an existing tag (Add / edit entry › Tag picker, a
/// long press on a tag): every category as a chip, several may be picked,
/// at least one stays. Season stands alone, as in the new-tag dialog:
/// picking it unpicks the rest, and picking another unpicks it. Moving a
/// tag (Other to Languages) is picking the new category and unpicking the
/// old one; the tag stays on all its entries (`SetTagCategories`).
/// [usage] says where the tag is used ("Used on 6 entries: as an actor on
/// 4, as a director on 2."). The optional Composers category has a chip
/// only while it is active ([composers], `Library.composersActive`), or
/// when the tag is in it. Null means cancel.
Future<List<TagCategory>?> showTagCategoriesDialog(
  BuildContext context, {
  required String name,
  required List<TagCategory> current,
  required String usage,
  required bool composers,
}) {
  return showAppDialog<List<TagCategory>>(
    context,
    builder: (context) => _TagCategoriesDialog(
      name: name,
      current: current,
      usage: usage,
      composers: composers || current.contains(TagCategory.composers),
    ),
  );
}

class _TagCategoriesDialog extends StatefulWidget {
  const _TagCategoriesDialog({
    required this.name,
    required this.current,
    required this.usage,
    required this.composers,
  });

  final String name;
  final List<TagCategory> current;
  final String usage;
  final bool composers;

  @override
  State<_TagCategoriesDialog> createState() => _TagCategoriesDialogState();
}

class _TagCategoriesDialogState extends State<_TagCategoriesDialog> {
  late Set<TagCategory> _picked = {...widget.current};

  void _tap(TagCategory category) {
    // At least one stays: the last one picked cannot be unpicked.
    final next = TagCategory.tapped(_picked, category);
    if (next.isNotEmpty) setState(() => _picked = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picked = [
      for (final c in TagCategory.values)
        if (_picked.contains(c)) c,
    ];
    return AppDialog(
      title: '#${widget.name}',
      body: widget.usage,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CATEGORIES', style: theme.textTheme.labelSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in TagCategory.shown(
                composers: widget.composers,
              ))
                Opacity(
                  opacity: _startsOver(_picked, category) ? 0.4 : 1,
                  child: PillChip(
                    label: category.label,
                    selected: _picked.contains(category),
                    style: PillChipStyle.accent,
                    horizontalPadding: 13,
                    onTap: () => _tap(category),
                  ),
                ),
            ],
          ),
        ],
      ),
      note:
          'A tag can be in several categories; only Season stands alone. At '
          'least one stays picked.',
      actions: [
        AppButton(
          label: 'Cancel',
          kind: AppButtonKind.outline,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Save',
          onPressed: () => Navigator.pop(context, picked),
        ),
      ],
    );
  }
}

/// "Used on 6 entries: as an actor on 4, as a director on 2." for a tag in
/// more than one category of [library] ("as a language on 3, as a music
/// genre on 1, as other on 1"), "Used on 3 entries." otherwise. The roles
/// go by count, largest first.
String tagUsageLabel(String name, Library library) {
  final total = library.entries.where((e) => e.tags.contains(name)).length;
  final head = 'Used on $total ${total == 1 ? 'entry' : 'entries'}';
  final categories = library.categoriesOf(name);
  if (categories.length < 2) return '$head.';
  final counts = [for (final c in categories) (c, library.countTagAs(name, c))]
    ..sort((a, b) => b.$2.compareTo(a.$2));
  final parts = [
    for (final (category, count) in counts)
      if (count > 0) '${category.asRole} on $count',
  ];
  return parts.isEmpty ? '$head.' : '$head: ${parts.join(', ')}.';
}

/// Whether a tap on [category] would start the dialog's picks over instead
/// of adding to them: Season while others are picked, or any other while
/// Season is.
bool _startsOver(Set<TagCategory> picked, TagCategory category) =>
    picked.isNotEmpty &&
    !picked.contains(category) &&
    !category.canJoin(picked);
