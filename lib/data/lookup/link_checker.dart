import '../models/day.dart';
import '../models/entry.dart';
import '../models/link_snapshot.dart';
import '../models/online_matches.dart';
import '../operations/operations.dart';
import '../repository/library_repository.dart';
import 'album_match.dart';
import 'album_match_service.dart';
import 'link_check.dart';
import 'link_check_store.dart';
import 'link_compare.dart';
import 'lookup_failure.dart';
import 'lookup_service.dart';

/// Checks the online links one title at a time (`link_check.dart` has the
/// rules), writes what it finds to `matches.json`, and carries out what the
/// owner answers on Settings › Library data (DESIGN.md 10c). Only findings
/// and decisions are written to the library's files; that a link was fine
/// stays on this phone ([store]).
class LinkChecker {
  LinkChecker({
    required this.repository,
    required this.lookups,
    required this.albums,
    required this.store,
    this.knownTracks,
    this.onRelinked,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final LibraryRepository repository;
  final LookupService lookups;
  final AlbumMatchService albums;
  final LinkCheckStore store;

  /// The album's fetched track list, when the phone has it: what a link
  /// that was dead before it was ever read is compared by.
  final Future<List<SeenTrack>> Function(Entry album)? knownTracks;

  /// Told that an entry's link changed here, so its cover is looked up anew.
  final void Function(String entryId)? onRelinked;
  final DateTime Function() _now;

  DateTime get _today => dayOf(_now());

  // The background check.

  /// Checks the next title that is due; false when none is. A source that
  /// gives no answer says nothing about the link: the title is asked again
  /// another time.
  Future<bool> checkNext() async {
    await store.load();
    final library = await repository.load();
    final matches = await repository.loadMatches();
    final entry = store.next(library, matches, lookups, now: _now());
    if (entry == null) return false;
    try {
      if (entry.source == null) {
        await _checkAlbum(entry, matches);
      } else {
        await _checkLink(entry, matches);
      }
    } on LookupException catch (e) {
      if (e.isTransient) {
        store.failed(_now());
      } else {
        // An answer that cannot be read: nothing learned, and nothing
        // gained by asking again soon.
        final source = entry.source ?? '';
        store.finish(
          entry.id,
          source: source,
          now: _now(),
          misses: store.misses(entry.id, source),
        );
      }
    } on Object {
      store.failed(_now());
      rethrow;
    }
    return true;
  }

  Future<void> _checkAlbum(Entry album, OnlineMatches matches) async {
    final found = await albums.lookUp(album, matches);
    store.finish(album.id, source: '', now: _now());
    // The album may have been linked or answered about meanwhile.
    final now = (await repository.load()).entryById(album.id);
    final answers = await repository.loadMatches();
    if (now == null || !now.isUnlinkedAlbum || answers.isQuiet(album.id)) {
      return;
    }
    final source = found?.candidate.source;
    if (source == answers.suggestions[album.id]?.source) return;
    await repository.applyMatches(
      source == null
          ? UnsuggestMatch(album.id)
          : SuggestMatch(album.id, source, _today),
    );
  }

  Future<void> _checkLink(Entry entry, OnlineMatches matches) async {
    final id = entry.id;
    final source = entry.source!;
    final outcome = await lookAtLink(
      lookups,
      LinkAsk(
        entry: entry,
        today: _today,
        last: await store.snapshot(id, source),
        tracks: entry.hasOwnTracks
            ? const []
            : await knownTracks?.call(entry) ?? const [],
        misses: store.misses(id, source),
        standing: LinkStanding.of(entry, matches),
      ),
    );
    final now = (await repository.load()).entryById(id);
    // An answer about a link the entry no longer has says nothing.
    if (now?.source != source) return store.failed(_now());
    switch (outcome) {
      case LinkWorks(:final snapshot):
        await store.keep(id, snapshot);
        store.finish(id, source: source, now: _now());
        final answers = await repository.loadMatches();
        if (answers.brokenOf(entry) != null || answers.isKept(entry)) {
          await repository.applyMatches(MendLink(id));
        }
      case LinkMissing(:final misses):
        store.finish(id, source: source, now: _now(), misses: misses);
      case LinkReplaced(:final last, :final to, :final reason, :final split):
        store.finish(id, source: to.source, now: _now());
        await store.keep(LinkCheckStore.before(id), last);
        await relink(id, to);
        await repository.applyMatches(
          NoteRelink(
            id,
            Relinked(
              from: source,
              to: to.source,
              reason: reason,
              date: _today,
              split: split,
            ),
          ),
        );
      case LinkBroken(:final notFound, :final last, :final replacement):
        store.finish(id, source: source, now: _now());
        final known = (await repository.loadMatches()).brokenOf(entry);
        // Flagged before: only a replacement is news.
        if (known != null && replacement == null) return;
        await repository.applyMatches(
          NoteBrokenLink(
            id,
            known?.withReplacement(replacement!) ??
                BrokenLink(
                  source: source,
                  notFound: notFound,
                  lastSeen: last,
                  replacement: replacement,
                ),
          ),
        );
    }
  }

  // What the owner answers.

  /// Puts the record [to] in the place of the entry's link. The ratings of
  /// an album move to its tracks as Connect moves them; a list made by hand
  /// and the owner's own cover stay.
  Future<void> relink(String entryId, LinkSnapshot to) async {
    final entry = (await repository.load()).entryById(entryId);
    final from = entry?.source;
    if (entry == null || from == null) return;
    final rated = entry.tracks != null && !entry.hasOwnTracks;
    await store.keep(entryId, to);
    await repository.apply(
      RelinkEntry(
        entryId,
        from: from,
        to: to.source,
        tracks: rated ? moveRatings(entry, candidateOf(to)).tracks : null,
      ),
    );
    onRelinked?.call(entryId);
  }

  Future<BrokenLink?> _broken(String entryId) async {
    final entry = (await repository.load()).entryById(entryId);
    return entry == null
        ? null
        : (await repository.loadMatches()).brokenOf(entry);
  }

  /// "Use replacement" on a broken link.
  Future<void> useReplacement(String entryId) async {
    final replacement = (await _broken(entryId))?.replacement;
    if (replacement != null) await relink(entryId, replacement);
  }

  /// "Unlink" on a broken link: the entry stays as it is, without one.
  Future<void> unlink(String entryId) async {
    final row = await _broken(entryId);
    if (row != null) {
      await repository.apply(RelinkEntry(entryId, from: row.source));
      onRelinked?.call(entryId);
    }
  }

  /// "Keep anyway" on a broken link.
  Future<void> keepAnyway(String entryId) async {
    final row = await _broken(entryId);
    if (row != null) {
      await repository.applyMatches(KeepBrokenLink(entryId, row.source));
    }
  }

  /// "Undo" on a link Libri replaced by itself: the old link is back, under
  /// Broken links, with the new one as its possible replacement.
  Future<void> undoRelink(String entryId) async {
    final entry = (await repository.load()).entryById(entryId);
    if (entry == null) return;
    final row = (await repository.loadMatches()).relinkedOf(entry);
    if (row == null) return;
    LinkSnapshot bare(String source) =>
        LinkSnapshot.ofEntry(entry.copyWith(source: source));
    final old =
        await store.snapshot(LinkCheckStore.before(entryId), row.from) ??
        bare(row.from);
    final now = await store.snapshot(entryId, row.to) ?? bare(row.to);
    await relink(entryId, old);
    await repository.applyMatches(
      NoteBrokenLink(
        entryId,
        BrokenLink(
          source: row.from,
          notFound: [row.date],
          lastSeen: old,
          replacement: now,
          seen: true,
        ),
      ),
    );
  }

  /// The match suggested for the album, as the Review screen compares it:
  /// the one this phone found, else read by the id another device found it
  /// under. Null when the catalog no longer has it. Throws
  /// [LookupException].
  Future<FoundMatch?> suggested(Entry album) async {
    final matches = await repository.loadMatches();
    final source = matches.suggestions[album.id]?.source;
    if (source == null) return null;
    await albums.load();
    final known = albums.found(album, matches);
    if (known?.candidate.source == source) return known;
    final read = await suggestedAlbum(lookups, source);
    return read == null ? null : FoundMatch(album, read);
  }

  /// The owner looked at the online links: nothing of them is news any
  /// more.
  Future<void> markSeen() async {
    final unseen = (await repository.loadMatches()).unseenIn(
      await repository.load(),
    );
    if (unseen.isEmpty) return;
    await repository.applyMatches(
      MarkLinksSeen([for (final (id, _) in unseen) id]),
    );
  }
}
