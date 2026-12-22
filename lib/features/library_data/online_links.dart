import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/images/large_cover.dart';
import '../../data/library_providers.dart';
import '../../data/lookup/album_match.dart';
import '../../data/lookup/link_check_store.dart';
import '../../data/lookup/lookup_service.dart';
import '../../data/models/entry.dart';
import '../../data/models/entry_kind.dart';
import '../../data/models/library.dart';
import '../../data/models/link_snapshot.dart';
import '../../data/models/media_type.dart';
import '../../data/models/online_matches.dart';
import '../../data/models/released.dart';
import '../../widgets/cached_image.dart';
import '../../widgets/cover_placeholder.dart';
import '../../widgets/labels.dart';

/// What the background check of the online links found and the owner
/// answered (DESIGN.md 10c), as the screens list it: the rows of
/// `matches.json` whose entry is still in the library.
class OnlineLinks {
  const OnlineLinks({
    this.suggestions = const [],
    this.broken = const [],
    this.relinked = const [],
    this.quiet = const [],
    this.unseen = const [],
  });

  factory OnlineLinks.of(Library library, OnlineMatches matches) => OnlineLinks(
    suggestions: matches.suggestionsIn(library),
    broken: matches.brokenIn(library),
    relinked: matches.relinkedIn(library),
    quiet: matches.quietIn(library),
    unseen: matches.unseenIn(library),
  );

  final List<(Entry, Suggestion)> suggestions;
  final List<(Entry, BrokenLink)> broken;
  final List<(Entry, Relinked)> relinked;

  /// The albums Libri suggests nothing for.
  final List<(Entry, DateTime?)> quiet;

  /// The entries with a row not seen yet, and the day it was written.
  final List<(String, DateTime)> unseen;

  /// The relinked titles not seen yet.
  int get newRelinks => relinked.where((row) => !row.$2.seen).length;

  /// The badge on Settings.
  int get waiting => suggestions.length + broken.length + newRelinks;

  /// "5 suggestions and 2 broken links to review", the line on Settings.
  String get summary {
    final review = [
      if (suggestions.isNotEmpty) countOf(suggestions.length, 'suggestion'),
      if (broken.isNotEmpty) countOf(broken.length, 'broken link'),
    ];
    if (review.isNotEmpty) return '${review.join(' and ')} to review';
    return newRelinks > 0
        ? '${countOf(newRelinks, 'link')} relinked automatically'
        : 'Covers, photos and online links';
  }
}

final onlineLinksProvider = Provider<OnlineLinks>((ref) {
  final library = ref.watch(libraryProvider).value;
  final matches = ref.watch(onlineMatchesProvider).value;
  return library == null || matches == null
      ? const OnlineLinks()
      : OnlineLinks.of(library, matches);
});

/// "Dec 14", with the year when it is not this one.
String linkDay(DateTime day, {required DateTime today}) =>
    comingSoonLabel(Released(day.year, day.month, day.day), today: today);

/// "Album", "Song", "Show": what a row says its title is.
String linkTypeLabel(Entry entry) => switch (entry.kind) {
  EntryKind.song when entry.type == MediaType.music => 'Song',
  _ when entry.type == MediaType.music => 'Album',
  _ => entry.type.singular,
};

/// The line about the background check: "Last full check Dec 21 · 577
/// albums, 268 movies, …", how far the first one is, or that it is still to
/// start.
String linkCheckLine(
  LinkCheckStore store,
  Library library,
  OnlineMatches matches,
  LookupService lookups, {
  required DateTime today,
}) {
  if (store.full case (:final day, :final counts)) {
    final counted = [
      for (final type in const [
        MediaType.music,
        MediaType.movies,
        MediaType.shows,
        MediaType.books,
        MediaType.games,
        MediaType.anime,
      ])
        if (counts[type] case final count? when count > 0)
          switch (type) {
            MediaType.music => countOf(count, 'album'),
            MediaType.anime => '$count anime',
            _ => countOf(count, type.singular.toLowerCase()),
          },
    ];
    return [
      'Last full check ${linkDay(day, today: today)}',
      if (counted.isNotEmpty) counted.join(', '),
    ].join(' · ');
  }
  return switch (store.progress(library, matches, lookups)) {
    (:final done, :final all) when all > 0 =>
      'First full check under way · $done of $all titles so far',
    _ => 'No check yet. The first one starts a few minutes after Libri opens.',
  };
}

/// The cover a record shows online, [width] wide, or the entry's
/// placeholder.
class SnapshotCover extends StatelessWidget {
  const SnapshotCover({
    super.key,
    required this.entry,
    required this.snapshot,
    required this.width,
  });

  final Entry entry;
  final LinkSnapshot snapshot;
  final double width;

  @override
  Widget build(BuildContext context) {
    final url = snapshot.cover;
    final square = entry.type == MediaType.music;
    return CachedImage(
      url: url,
      largeUrl: url == null ? null : largeCoverUrl(url, square: square),
      width: width,
      height: width / CoverPlaceholder.aspectRatio(entry.type),
      borderRadius: BorderRadius.circular(8),
      placeholder: CoverPlaceholder.of(entry, width: width),
    );
  }
}
