import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/lookup/link_compare.dart';
import '../../data/lookup/lookup_providers.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_kind.dart';
import '../../data/models/link_snapshot.dart';
import '../../data/models/media_type.dart';
import '../../data/models/online_matches.dart';
import '../../data/models/season.dart';
import '../../theme/app_theme.dart';
import '../../widgets/answer_footer.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/compared_columns.dart';
import '../../widgets/page_header.dart';
import '../../widgets/row_ink_well.dart';
import '../entry/album_match_review_screen.dart';
import '../entry/entry_form_screen.dart';
import '../entry/new_entry_screen.dart';
import 'online_links.dart';
import 'pager.dart';
import 'suggestions_screen.dart';

/// Settings › Library data › Broken link: what a dead link last showed and
/// what may take its place, one title after the other, with the details of
/// both in one list and what differs in orange. Nothing about the entry
/// changes until one of the answers is given; the screen closes after the
/// last.
class BrokenLinksScreen extends ConsumerStatefulWidget {
  const BrokenLinksScreen({super.key});

  /// "Gone online since Dec 14 (checked 3 times). Your entry is unchanged."
  static String goneLine(BrokenLink row, {required DateTime today}) {
    final days = row.notFound;
    if (days.isEmpty) return 'Gone online. Your entry is unchanged.';
    final checked = days.length > 1 ? ' (checked ${days.length} times)' : '';
    return 'Gone online since ${linkDay(days.first, today: today)}$checked. '
        'Your entry is unchanged.';
  }

  static const noReplacement = 'Libri found no replacement.';

  @override
  ConsumerState<BrokenLinksScreen> createState() => _BrokenLinksScreenState();
}

class _BrokenLinksScreenState extends ConsumerState<BrokenLinksScreen> {
  final _pager = RowPager();
  final _scroll = ScrollController();
  bool _details = true;

  /// The seasons whose episodes are listed, of the title shown.
  final _open = <int>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(List<String> ids, int step) {
    setState(() {
      _pager.move(ids, step);
      _open.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// "Find a new match…": the lookup, on the entry's title. An album's pick
  /// is reviewed like any album match; another type's fills in the edit
  /// form, which saves it.
  Future<void> _find(Entry entry, BrokenLink row) async {
    if (entry.kind == EntryKind.album) {
      await findReplacementAlbum(context, entry);
      return;
    }
    final picked = await openMatchPicker(
      context,
      type: entry.type,
      title: entry.title,
      kind: entry.type == MediaType.music ? entry.kind : null,
    );
    if (picked == null || !mounted) return;
    await openEditEntryForm(context, entry, match: picked);
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(onlineLinksProvider).broken;
    final ids = [for (final (entry, _) in rows) entry.id];
    final at = _pager.placeIn(ids);
    if (at == null) return const ClosedReview();
    final (entry, row) = rows[at];
    final checker = ref.read(linkCheckerProvider);
    final single = rows.length == 1;
    void answer(Future<void> Function(String entryId) apply) {
      _open.clear();
      if (_scroll.hasClients) _scroll.jumpTo(0);
      unawaited(apply(entry.id));
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Broken links',
              subtitle:
                  '${at + 1} of ${rows.length} · This link stopped working',
              smallTitle: true,
              onBack: () => Navigator.maybePop(context),
              pager: PagerButtons(
                onPrevious: single ? null : () => _go(ids, -1),
                onNext: single ? null : () => _go(ids, 1),
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey(entry.id),
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: _body(entry, row),
              ),
            ),
            AnswerFooter(
              second: AnswerButton(
                'Find a new match…',
                () => unawaited(_find(entry, row)),
              ),
              main: row.replacement == null
                  ? null
                  : AnswerButton(
                      'Use replacement',
                      () => answer(checker.useReplacement),
                    ),
              quiet: [
                AnswerButton('Keep anyway', () => answer(checker.keepAnyway)),
                AnswerButton(
                  'Unlink',
                  () => answer(checker.unlink),
                  danger: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(Entry entry, BrokenLink row) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13.5,
      height: 1.3,
      color: LibraryColors.of(context).muted,
    );
    final today = seasonClock();
    final (last, their) = (row.lastSeen, row.replacement);
    final details = linkDetails(
      last,
      their,
      entry.type,
      day: (day) => linkDay(day, today: DateTime(day.year)),
    );
    return [
      Text(BrokenLinksScreen.goneLine(row, today: today), style: muted),
      const SizedBox(height: 10),
      ComparedColumns([
        _column(entry, 'Last seen on the link', last, null),
        if (their != null) _column(entry, 'Possible replacement', their, last),
      ]),
      if (their == null) ...[
        const SizedBox(height: 12),
        Text(BrokenLinksScreen.noReplacement, style: muted),
      ],
      if (details.isNotEmpty) ...[
        const SizedBox(height: 4),
        _DetailsToggle(
          open: _details,
          onTap: () => setState(() => _details = !_details),
        ),
        if (_details) ...[
          if (their != null) ...[
            Text(linkEvidence(entry, last, their), style: muted),
            const SizedBox(height: 4),
          ],
          for (final line in details) ..._detail(line),
        ],
      ],
    ];
  }

  ComparedColumn _column(
    Entry entry,
    String heading,
    LinkSnapshot side,
    LinkSnapshot? other,
  ) => ComparedColumn(
    heading: heading,
    cover: SnapshotCover(
      entry: entry,
      snapshot: side,
      width: entry.type == MediaType.music ? 72 : 64,
    ),
    title: wordRuns(side.title, other?.title),
    lines: [
      if (side.creator case final creator? when creator.isNotEmpty)
        wordRuns(creator, other?.creator),
      ...factLines(side, other),
    ],
  );

  List<Widget> _detail(DetailLine line) => switch (line) {
    ItemLine() => [_ItemRow(line)],
    MatchingLine(:final count) => [_MatchingRow(count)],
    DiscLine() => [_DiscRow(line)],
    FactLine() => [_FactRow(line)],
    SeasonLine() => [
      _SeasonRow(
        line,
        open: _open.contains(line.number),
        onTap: () => setState(() {
          if (!_open.remove(line.number)) _open.add(line.number);
        }),
      ),
      if (_open.contains(line.number))
        for (final episode in line.episodes)
          switch (episode) {
            ItemLine() => _ItemRow(episode, episode: true),
            MatchingLine(:final count) => _MatchingRow(count),
            _ => const SizedBox.shrink(),
          },
    ],
  };
}

/// The styles of the lines under "Show details".
TextStyle _titleStyle(BuildContext context, {bool differs = false}) =>
    Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontSize: 16,
      height: 1.2,
      color: differs ? LibraryColors.of(context).differs : null,
    );

TextStyle _asideStyle(BuildContext context, {bool differs = false}) {
  final colors = LibraryColors.of(context);
  return Theme.of(context).textTheme.bodyMedium!.copyWith(
    fontSize: 14,
    height: 1.2,
    color: differs ? colors.differs : colors.muted,
  );
}

/// "Show details" and "Hide details", a full-width button.
class _DetailsToggle extends StatelessWidget {
  const _DetailsToggle({required this.open, required this.onTap});

  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: RowInkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            StrokeIcon(
              open ? AppIcons.chevronDown : AppIcons.chevronRight,
              size: 16,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                open ? 'Hide details' : 'Show details',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A line of the list, a hairline under it.
class _Line extends StatelessWidget {
  const _Line({required this.minHeight, required this.child});

  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: minHeight),
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: LibraryColors.of(context).divider),
      ),
    ),
    child: child,
  );
}

/// A track or an episode: its number, title and length or day; orange when
/// one side alone has it, and else with the replacement's version under it
/// where that differs.
class _ItemRow extends StatelessWidget {
  const _ItemRow(this.line, {this.episode = false});

  final ItemLine line;
  final bool episode;

  @override
  Widget build(BuildContext context) {
    final only = line.only != null;
    final title = _titleStyle(
      context,
      differs: only,
    ).copyWith(fontSize: episode ? 15 : 16);
    final aside = _asideStyle(
      context,
      differs: only,
    ).copyWith(fontSize: episode ? 13.5 : 14);
    final theirs = _asideStyle(
      context,
      differs: true,
    ).copyWith(fontWeight: FontWeight.w500);
    return MergeSemantics(
      child: _Line(
        minHeight: episode ? 38 : 40,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Under the season's name.
                if (episode) const SizedBox(width: 24),
                SizedBox(
                  width: MediaQuery.textScalerOf(context)
                      .scale(episode ? 26 : 34),
                  child: Text('${line.number}', style: aside),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.title,
                        style: title,
                        // One line for a title that matches; one that
                        // differs may do so at its end.
                        maxLines: only || line.theirTitle != null ? null : 1,
                        overflow: only || line.theirTitle != null
                            ? null
                            : TextOverflow.ellipsis,
                      ),
                      if (line.theirTitle case final their?) ...[
                        const SizedBox(height: 2),
                        Text(their, style: theirs),
                      ],
                    ],
                  ),
                ),
                if (line.aside != null || line.theirAside != null) ...[
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (line.aside case final own?) Text(own, style: aside),
                      if (line.theirAside case final their?) ...[
                        const SizedBox(height: 2),
                        Text(their, style: theirs),
                      ],
                    ],
                  ),
                ],
              ],
            ),
            // The color alone does not say which side has it.
            if (line.only case final only?)
              Semantics(label: only.label, child: const SizedBox.shrink()),
          ],
        ),
      ),
    );
  }
}

/// "… 10 more, all matching".
class _MatchingRow extends StatelessWidget {
  const _MatchingRow(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => _Line(
    minHeight: 36,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 26),
        child: Text('… $count more, all matching', style: _asideStyle(context)),
      ),
    ),
  );
}

/// "Disc 2" over its tracks, with how many and how long at the end; orange
/// when one side alone has it.
class _DiscRow extends StatelessWidget {
  const _DiscRow(this.line);

  final DiscLine line;

  @override
  Widget build(BuildContext context) {
    final only = line.only != null;
    return MergeSemantics(
      child: Semantics(
        header: true,
        child: _Line(
          minHeight: 44,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Disc ${line.number}',
                      style: _titleStyle(
                        context,
                        differs: only,
                      ).copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    if (line.only case final only?) ...[
                      const SizedBox(height: 2),
                      Text(
                        only.label,
                        style: _asideStyle(
                          context,
                          differs: true,
                        ).copyWith(fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(line.aside, style: _asideStyle(context, differs: only)),
                  if (line.theirAside case final their?) ...[
                    const SizedBox(height: 2),
                    Text(
                      their,
                      style: _asideStyle(
                        context,
                        differs: true,
                      ).copyWith(fontWeight: FontWeight.w500),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Season 2 · 2025", with how many episodes it has; a button that lists
/// them.
class _SeasonRow extends StatelessWidget {
  const _SeasonRow(this.line, {required this.open, required this.onTap});

  final SeasonLine line;
  final bool open;
  final VoidCallback onTap;

  static String _episodes(int count) =>
      '$count ${count == 1 ? 'episode' : 'episodes'}';

  @override
  Widget build(BuildContext context) {
    final only = line.only != null;
    final colors = LibraryColors.of(context);
    final opens = line.episodes.isNotEmpty;
    final row = _Line(
      minHeight: 48,
      child: Row(
        children: [
          if (opens)
            StrokeIcon(
              open ? AppIcons.chevronDown : AppIcons.chevronRight,
              size: 16,
              color: colors.muted,
            )
          else
            const SizedBox(width: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  // The specials are of many years.
                  line.year == null || line.number == 0
                      ? line.name
                      : '${line.name} · ${line.year}',
                  style: _titleStyle(
                    context,
                    differs: only,
                  ).copyWith(fontWeight: FontWeight.w500),
                ),
                if (line.only case final only?) ...[
                  const SizedBox(height: 2),
                  Text(
                    only.label,
                    style: _asideStyle(
                      context,
                      differs: true,
                    ).copyWith(fontSize: 13),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (line.count > 0)
                Text(
                  _episodes(line.count),
                  style: _asideStyle(context, differs: only),
                ),
              if (line.theirCount case final their?) ...[
                const SizedBox(height: 2),
                Text(
                  _episodes(their),
                  style: _asideStyle(
                    context,
                    differs: true,
                  ).copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    if (!opens) return MergeSemantics(child: row);
    return Semantics(
      button: true,
      expanded: open,
      child: RowInkWell(onTap: onTap, child: row),
    );
  }
}

/// "Runtime", "118 min", and under it the replacement's where it differs.
class _FactRow extends StatelessWidget {
  const _FactRow(this.line);

  final FactLine line;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: _Line(
      minHeight: 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(112),
            child: Text(line.label, style: _asideStyle(context)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.value, style: _titleStyle(context)),
                if (line.theirs case final their?) ...[
                  const SizedBox(height: 2),
                  Text(
                    their,
                    style: _titleStyle(
                      context,
                      differs: true,
                    ).copyWith(fontWeight: FontWeight.w500),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
