import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;

import '../models/entry.dart';
import '../models/online_matches.dart';
import '../storage/json_file.dart';
import 'album_match.dart';
import 'lookup_failure.dart';
import 'lookup_service.dart';
import 'music_source.dart';
import 'text_clean.dart';
import 'track_info.dart';

/// A match found for an album, with how many of the album's tracks it has.
class FoundMatch {
  FoundMatch(Entry album, this.candidate) : fit = fitAlbum(album, candidate);

  final AlbumCandidate candidate;
  final TrackFit fit;

  int get matched => fit.matched;
}

/// Looks for the album an entry may be (Entry › Details: album, possible
/// match) and remembers the answers in `album_matches.json` in the app cache
/// folder. The rule is in `album_match.dart`. Looking writes nothing to the
/// library or to `matches.json`: only Connect links an album.
class AlbumMatchService {
  AlbumMatchService({
    required this.lookups,
    this.cache,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final LookupService lookups;

  /// Null keeps the answers in memory only (the tests).
  final JsonFile? cache;
  final DateTime Function() _now;

  /// How long an answer stands, and how long a look that failed is not
  /// tried again.
  static const lookAgain = Duration(days: 14);
  static const retry = Duration(minutes: 10);

  /// Written into the file; 2 since the track lists in it have discs. An
  /// older file is looked for again.
  static const version = 2;

  /// The most candidates whose tracks are asked for.
  static const mostAsked = 40;

  final _records = <String, _Record>{};
  final _failed = <String, (String, DateTime)>{};
  final _looking = <String, Future<AlbumCandidate?>>{};
  Future<void>? _loading;

  /// Reads the answers once.
  Future<void> load() => _loading ??= () async {
    final json = await cache?.read();
    if (json?['version'] != version) return;
    if (json?['albums'] case final Map<String, Object?> rows) {
      for (final MapEntry(:key, :value) in rows.entries) {
        if (_Record.fromJson(value) case final record?) {
          _records.putIfAbsent(key, () => record);
        }
      }
    }
  }();

  /// What an answer was found for: the fields the rule goes by. Another
  /// title or track list, or another match declined, asks again.
  static String keyFor(Entry album, List<String> declined) => [
    album.title,
    album.creator ?? '',
    album.year ?? '',
    declined.join(' '),
    // "2-5" on the second of several discs, "5" on one.
    for (final track in album.tracks ?? const [])
      '${track.disc == null ? '' : '${track.disc}-'}${track.n ?? ''} '
          '${track.title}',
  ].join('\n');

  _Record? _recordOf(Entry album, OnlineMatches matches) {
    final record = _records[album.id];
    return record?.key == keyFor(album, matches.declinedOf(album.id))
        ? record
        : null;
  }

  /// The match found for the album as it is, suggested or not. Null before
  /// [load].
  FoundMatch? found(Entry album, OnlineMatches matches) =>
      _recordOf(album, matches)?.foundFor(album);

  /// The match to suggest for the album, of those already known.
  FoundMatch? suggestion(Entry album, OnlineMatches matches) =>
      album.isUnlinkedAlbum && !matches.isStopped(album.id)
      ? found(album, matches)
      : null;

  /// The match to suggest for the album when its details open, looked for
  /// when no fresh answer is known. The requests wait for everything else's;
  /// one that fails suggests nothing.
  Future<FoundMatch?> suggest(Entry album, OnlineMatches matches) async {
    if (!album.isUnlinkedAlbum || matches.isStopped(album.id)) return null;
    await load();
    final key = keyFor(album, matches.declinedOf(album.id));
    final failed = switch (_failed[album.id]) {
      (final asked, final at) => asked == key && _now().difference(at) < retry,
      null => false,
    };
    if (!failed) {
      try {
        return await lookUp(album, matches);
      } on LookupException {
        // Said nowhere: nobody asked for this look.
      }
    }
    return suggestion(album, matches);
  }

  /// [suggest] for the background check (`link_checker.dart`), which has to
  /// know when nothing answered: throws [LookupException] then.
  Future<FoundMatch?> lookUp(Entry album, OnlineMatches matches) async {
    await load();
    final record = _recordOf(album, matches);
    if (record == null || _now().difference(record.looked) >= lookAgain) {
      await look(album, matches);
    }
    return suggestion(album, matches);
  }

  /// Looks for the album now and remembers the answer: the clear winner, or
  /// null. Throws [LookupException] when a request fails.
  Future<AlbumCandidate?> look(Entry album, OnlineMatches matches) {
    final declined = matches.declinedOf(album.id);
    final key = keyFor(album, declined);
    return _looking['${album.id}\n$key'] ??= () async {
      try {
        await load();
        final found = await _look(album, declined);
        _failed.remove(album.id);
        _records[album.id] = _Record(key: key, looked: _now(), found: found);
        _save();
        return found;
      } on LookupException {
        _failed[album.id] = (key, _now());
        rethrow;
      } finally {
        unawaited(_looking.remove('${album.id}\n$key'));
      }
    }();
  }

  /// One request after the other. One that fails ends the look: with a
  /// candidate unread there is no telling whether the best is clear.
  Future<AlbumCandidate?> _look(Entry album, List<String> declined) async {
    final catalog = lookups.standardMusic;
    if (catalog == null) {
      throw const LookupException(LookupFailure.notConfigured);
    }
    final artist = album.creator?.trim() ?? '';
    final titled = await catalog.albumsTitled(
      looseTitle(album.title),
      artist: artist.isEmpty || isVariousArtists(artist) ? null : artist,
    );
    var candidates = <AlbumCandidate>[];
    final seen = <String>{};
    for (final (album: hit, :tracks) in titled) {
      final candidate = AlbumCandidate.of(hit, count: tracks);
      if (seen.add(candidate.source) &&
          passesFor(album, candidate, declined: declined)) {
        candidates.add(candidate);
      }
    }
    final own = album.tracks?.length ?? 0;
    if (own > 0) {
      // Too few tracks to have enough of the album's: not worth asking.
      candidates = [
        for (final c in candidates)
          if (c.count == null || 100 * c.count! >= matchShare * own) c,
      ];
      if (album.hasOwnTracks) {
        // The nearest count first; the catalog's order among equals.
        int far(AlbumCandidate c) =>
            c.count == null ? -1 : (c.count! - own).abs();
        final order = [for (final (i, c) in candidates.indexed) (i, c)]
          ..sort((a, b) {
            final by = far(a.$2).compareTo(far(b.$2));
            return by != 0 ? by : a.$1.compareTo(b.$1);
          });
        candidates = [for (final (_, c) in order) c];
      }
      if (candidates.length > mostAsked) {
        candidates = candidates.sublist(0, mostAsked);
      }
    }
    final asked = <AlbumCandidate>[];
    for (var candidate in candidates) {
      if (album.year != null && candidate.released == null) {
        candidate = candidate.copyWith(
          released: await lookups
              .sourceOf(candidate.source)
              ?.releaseDate(candidate.source),
        );
        if (!passesFor(album, candidate, declined: declined)) continue;
      }
      if (own > 0) {
        candidate = candidate.copyWith(
          tracks: await catalog.albumTracks(candidate.source),
        );
      }
      asked.add(candidate);
      // Without tracks a second candidate already settles it.
      if (own == 0 && asked.length > 1) return null;
    }
    final best = suggestMatch(album, asked, declined: declined);
    return best == null ? null : fill(best);
  }

  /// The candidate with what is not known of it yet: its date and its
  /// tracks, from the catalog that lists it. Throws [LookupException].
  Future<AlbumCandidate> fill(AlbumCandidate candidate) async {
    final source = lookups.sourceOf(candidate.source);
    if (source == null) return candidate;
    var filled = candidate;
    if (filled.released == null) {
      filled = filled.copyWith(
        released: await source.releaseDate(candidate.source),
      );
    }
    if (filled.tracks.isEmpty && source is TrackSource) {
      final List<TrackInfo> tracks = await (source as TrackSource).albumTracks(
        candidate.source,
      );
      filled = filled.copyWith(tracks: tracks);
    }
    return filled;
  }

  /// Drops the answers for entries not in [ids] and returns the covers of
  /// the matches still known, which the image cache keeps.
  Future<Set<String>> prune(Set<String> ids) async {
    await load();
    final before = _records.length;
    _records.removeWhere((id, _) => !ids.contains(id));
    if (_records.length != before) _save();
    return {for (final record in _records.values) ?record.found?.coverUrl};
  }

  void _save() {
    final cache = this.cache;
    if (cache == null) return;
    // A cache's failed write is not worth more than a line in the log.
    unawaited(
      cache
          .write({
            'version': version,
            'albums': {
              for (final MapEntry(:key, :value) in _records.entries)
                key: value.toJson(),
            },
          })
          .catchError((Object e) => debugPrint('album matches: $e')),
    );
  }
}

/// One look's answer: the match found, or none.
class _Record {
  _Record({required this.key, required this.looked, this.found});

  final String key;
  final DateTime looked;
  final AlbumCandidate? found;
  FoundMatch? _match;

  /// [found] with its count, made once: the [key] holds what it depends on.
  FoundMatch? foundFor(Entry album) => switch (found) {
    final found? => _match ??= FoundMatch(album, found),
    null => null,
  };

  static _Record? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final key = json['key'];
    final looked = json['looked'];
    final at = looked is String ? DateTime.tryParse(looked) : null;
    if (key is! String || at == null) return null;
    return _Record(
      key: key,
      looked: at,
      found: AlbumCandidate.fromJson(json['found']),
    );
  }

  Map<String, Object?> toJson() => {
    'key': key,
    'looked': looked.toUtc().toIso8601String(),
    'found': ?found?.toJson(),
  };
}
