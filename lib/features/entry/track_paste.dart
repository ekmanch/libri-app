/// A track list pasted as text, read into tracks: a plain list ("1. Hometown
/// Glory 4:31"), or one copied from Discogs with its discs ("2-5", "CD2-5",
/// "2.05", a line "CD 2"), its work headings ("Symphony No. 1 in C Major,
/// Op. 21" over its movements) and its credits ("Piano – Christoph
/// Eschenbach"), which are left out. Pure; Edit tracks shows what it found and
/// adds it. The rules are the desktop app's (libri-kde `src/track_paste.rs`),
/// so a list pastes the same on both.
library;

import 'dart:math' as math;

import '../../data/discs.dart';
import '../../data/models/link_snapshot.dart' show secondsOf;

/// A pasted track. [length] is "" when the list has none; [work] is the
/// heading it sits under.
typedef PastedTrack = ({String title, String length, String? work});

/// The tracks of one disc, in the order of the list, with its number and its
/// name when the list says them.
class PastedDisc {
  PastedDisc(this.number, this.name);

  final int? number;
  final String? name;
  final List<PastedTrack> tracks = [];
}

/// What a pasted list holds.
class PastedList {
  const PastedList(this.discs);

  final List<PastedDisc> discs;

  int get trackCount => discs.fold(0, (sum, disc) => sum + disc.tracks.length);

  /// How many work headings stand over tracks.
  int get workCount => discs.fold(
    0,
    (sum, disc) =>
        sum +
        workGroups(disc.tracks.map((track) => track.work))
            .where((group) => group.work != null)
            .length,
  );

  /// "Found 13 discs, 117 tracks, 19 work headings.", the discs and the
  /// headings only when there are any; null for an empty list.
  String? get found => trackCount == 0
      ? null
      : 'Found ${[if (discs.length > 1) discsText(discs.length), tracksText(trackCount), if (workCount > 0) countOf(workCount, 'work heading')].join(', ')}.';
}

/// A line as it is read, before its neighbors say what it is.
sealed class _Line {
  const _Line();
}

/// "CD 2", "Disc 2: Bonus tracks".
class _DiscLine extends _Line {
  const _DiscLine(this.number, this.name);
  final int number;
  final String? name;
}

/// A line with a position in front ("2-5", "7" and a tab, "A1" and a tab): a
/// track for certain.
class _TrackLine extends _Line {
  const _TrackLine(this.disc, this.title, this.length);
  final int? disc;
  final String title;
  final String length;
}

/// Only a length: the one of the track or heading above its credits.
class _LengthLine extends _Line {
  const _LengthLine(this.length);
  final String length;
}

/// "Choir – Wiener Singverein".
class _CreditLine extends _Line {
  const _CreditLine();
}

/// Anything else: a track of a plain list, or a work heading.
class _TextLine extends _Line {
  const _TextLine(this.title, this.length);
  final String title;
  final String length;
}

/// A track or a heading, once the lines are told apart.
class _Item {
  _Item(this.disc, this.title, this.length, {required this.placed});

  bool heading = false;
  final int? disc;
  final String title;
  String length;

  /// It had a position of its own.
  final bool placed;
}

typedef _Read = ({int? disc, PastedTrack track});

/// Reads a pasted list. A list without positions of discs is read line by
/// line: a number in front goes ("1.", "01 -", "3)"; a bare "1 " only when
/// every line starts with one, so "99 Problems" alone keeps its name), and a
/// length at the end is picked up ("4:31", "(4:31)").
PastedList parseTrackList(String pasted) {
  final raw = [
    for (final line in pasted.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  // "2-5" and "2.05" are positions when a tab follows or when more than one
  // line has one: a title may start so by itself.
  final several = raw.where((line) => _discPosition(line) != null).length > 1;
  final lines = [for (final line in raw) _readLine(line, several)];
  final placed = lines.any((line) => line is _TrackLine);
  final onDiscs = lines.any((line) => line is _TrackLine && line.disc != null);
  if (!placed) {
    _readPlain(lines);
  } else if (!onDiscs) {
    // "5" and a tab on one line, "4." on another: both are numbers.
    for (final (i, line) in lines.indexed) {
      if (line is! _TextLine) continue;
      final rest = _stripNumber(line.title, bare: false);
      if (rest != null) lines[i] = _TrackLine(null, rest, line.length);
    }
  }
  _dropCredits(lines, placed);

  final names = <(int, String)>[];
  int? disc;
  final items = <_Item>[];
  for (final line in lines) {
    switch (line) {
      case _DiscLine(:final number, :final name):
        disc = number;
        if (name != null) names.add((number, name));
      case _TrackLine():
        disc = line.disc ?? disc;
        items.add(_Item(disc, line.title, line.length, placed: true));
      case _LengthLine(:final length):
        if (items.isNotEmpty && items.last.length.isEmpty) {
          items.last.length = length;
        }
      case _CreditLine():
        break;
      case _TextLine(:final title, :final length):
        items.add(_Item(disc, title, length, placed: false));
    }
  }
  _findHeadings(items, placed);
  final tracks = _underWorks(items);
  return _byDisc(placed ? tracks : _stripNumbers(tracks), names);
}

/// One line on its own.
_Line _readLine(String line, bool discPositions) {
  if (_isLength(line)) return _LengthLine(line);
  if (_discLine(line) case final disc?) return disc;
  _TrackLine track(int? disc, String rest) {
    final (title, length) = _columns(rest);
    return _TrackLine(disc, title, length);
  }

  final position = _discPosition(line);
  if (position != null && (position.certain || discPositions)) {
    return track(position.disc, position.rest);
  }
  // "7" or "A1" in a column of its own.
  final tab = line.indexOf('\t');
  if (tab >= 0) {
    final first = line
        .substring(0, tab)
        .trim()
        .replaceFirst(RegExp(r'[.)]+$'), '');
    final rest = line.substring(tab + 1);
    if (first.isNotEmpty &&
        rest.trim().isNotEmpty &&
        RegExp(r'^[A-Z]?\d{0,3}$').hasMatch(first)) {
      return track(null, rest);
    }
  }
  final (title, length) = _columns(line);
  return _TextLine(title, length);
}

/// "CD 2", "Disc 2", "DISC 2: Bonus tracks", "CD2 – Live".
_DiscLine? _discLine(String line) {
  final rest = _afterDiscWord(line);
  if (rest == null) return null;
  final digits = _digits(rest);
  final number = digits > 9 ? 0 : int.parse(rest.substring(0, digits));
  if (number < 1 || number >= 100) return null;
  final after = rest.substring(digits).trim();
  if (after.isEmpty) return _DiscLine(number, null);
  if (!after.startsWith(RegExp('[:.·–—-]'))) return null;
  final name = after.substring(1).trim();
  // "CD2-5" is a track's position.
  if (_digits(name) > 0) return null;
  return _DiscLine(number, name.isEmpty ? null : name);
}

/// What follows "CD", "Disc" or "Disk" when a digit does.
String? _afterDiscWord(String line) => RegExp(
  r'^(?:cd|disc|disk)\s*(\d.*)$',
  caseSensitive: false,
  dotAll: true,
).firstMatch(line)?[1];

/// How many digits [text] starts with.
int _digits(String text) => RegExp(r'^\d*').firstMatch(text)![0]!.length;

/// The disc of a position in front ("2-5", "2.05", "CD2-5") and the rest of
/// the line. [certain] says whether it can be nothing else: after "CD", or
/// with a tab behind it.
({int disc, String rest, bool certain})? _discPosition(String line) {
  final named = _afterDiscWord(line);
  final match = RegExp(
    r'^(\d{1,2})[-–.]\d{1,3}(?!\d)([\s.):].*)$',
    dotAll: true,
  ).firstMatch(named ?? line);
  if (match == null) return null;
  final disc = int.parse(match[1]!);
  final after = match[2]!;
  final title = after.replaceFirst(RegExp(r'^[.):]+'), '').trimLeft();
  if (disc == 0 || title.isEmpty) return null;
  return (
    disc: disc,
    rest: title,
    certain: named != null || after.startsWith('\t'),
  );
}

/// The title and length of what is left of a line: the columns of a copied
/// table in one, without its tabs.
(String, String) _columns(String rest) =>
    _splitLength(rest.trim().split(RegExp(r'\s+')).join(' '));

/// A plain list: which of its lines start with a number is only known from
/// all of them. The numbers stay for now, since they tell movements.
void _readPlain(List<_Line> lines) {
  final texts = lines.whereType<_TextLine>();
  final bare =
      texts.length > 1 &&
      texts.every((line) => _stripNumber(line.title, bare: true) != null);
  if (!bare) return;
  for (final (i, line) in lines.indexed) {
    if (line is! _TextLine || _stripNumber(line.title, bare: false) != null) {
      continue;
    }
    final rest = _stripNumber(line.title, bare: true);
    if (rest != null) lines[i] = _TextLine(rest, line.length);
  }
}

/// Marks the credits: "Role – Name" with no length. In a plain list, where
/// "Artist – Title" looks the same, only beside lines that have a number or a
/// length.
void _dropCredits(List<_Line> lines, bool placed) {
  final known = lines.any(
    (line) =>
        line is _TextLine &&
        (line.length.isNotEmpty ||
            _stripNumber(line.title, bare: false) != null),
  );
  if (!placed && !known) return;
  for (final (i, line) in lines.indexed) {
    if (line is _TextLine && line.length.isEmpty && _isCredit(line.title)) {
      lines[i] = const _CreditLine();
    }
  }
}

/// "Soprano Vocals – Janet Perry": words, a dash with spaces around it, a
/// name. No role has a number, as a work's name does.
bool _isCredit(String text) {
  var at = text.indexOf(' – ');
  if (at < 0) at = text.indexOf(' — ');
  if (at < 0) return false;
  final role = text.substring(0, at);
  return role.trim().isNotEmpty &&
      text.substring(at + 3).trim().isNotEmpty &&
      !role.contains(RegExp('[0-9]'));
}

/// A movement's number: 2 for "2. Andante cantabile".
int? _movement(String title) {
  final digits = _digits(title);
  if (!title.startsWith(RegExp('[.)]'), digits) ||
      _stripNumber(title, bare: false) == null) {
    return null;
  }
  return int.parse(title.substring(0, digits));
}

/// How far a work's length may be from its movements' sum: each is rounded.
int _tolerance(int tracks) => math.max(tracks, 2);

/// How many of the tracks from [from] on add up to [length]: the nearest sum.
int? _covered(
  String length,
  List<_Item> items,
  int from, {
  required bool exact,
}) {
  final whole = secondsOf(length);
  if (whole == null) return null;
  var sum = 0;
  int? least;
  int? best;
  for (var at = from; at < items.length && !items[at].heading; at++) {
    final seconds = secondsOf(items[at].length);
    if (seconds == null) break;
    sum += seconds;
    final count = at - from + 1;
    final off = (sum - whole).abs();
    if (count > 1 &&
        off <= (exact ? 0 : _tolerance(count)) &&
        (least == null || off < least)) {
      least = off;
      best = count;
    }
  }
  return best;
}

/// Tells the headings from the tracks among the lines without a position: one
/// whose length is the sum of the tracks after it, one over numbered
/// movements, and in a list with positions one without a length. A line with
/// nothing under it is a track.
void _findHeadings(List<_Item> items, bool placed) {
  final anyNumbered = items.any((item) => _movement(item.title) != null);
  // From the end, since a heading's tracks end at the next heading.
  for (var at = items.length - 2; at >= 0; at--) {
    final item = items[at];
    final next = items[at + 1];
    if (item.placed || (!placed && _movement(item.title) != null)) continue;
    // Over another heading: it has no tracks of its own and goes.
    final bare = placed && item.length.isEmpty;
    if (next.heading) {
      item.heading = bare;
      continue;
    }
    final starts = _movement(next.title) == 1;
    final bool covers;
    if (placed || anyNumbered) {
      final count = _covered(item.length, items, at + 1, exact: false);
      covers =
          count != null &&
          (placed ||
              items
                  .getRange(at + 1, at + 1 + count)
                  .every((track) => _movement(track.title) != null));
    } else {
      // Songs may add up by chance: only exactly, and either three of them or
      // under a title with an opus number.
      final count = _covered(item.length, items, at + 1, exact: true);
      covers = count != null && (count > 2 || opusAt(item.title) != null);
    }
    item.heading = starts || covers || bare;
  }
}

/// The tracks, each with the heading it sits under and its disc.
List<_Read> _underWorks(List<_Item> items) {
  final tracks = <_Read>[];
  String? work;
  var left = 0;
  for (final (at, item) in items.indexed) {
    if (item.heading) {
      work = item.title;
      left = _reach(items, at);
      continue;
    }
    tracks.add((
      disc: item.disc,
      track: (
        title: item.title,
        length: item.length,
        work: left > 0 ? work : null,
      ),
    ));
    if (left > 0) left--;
  }
  return tracks;
}

/// How many of the tracks after the heading at [at] are its own: those that
/// add up to its length, else all to the next heading or the end of the disc,
/// but not those at the end that are works themselves ("Wellington's Victory,
/// Op. 91").
int _reach(List<_Item> items, int at) {
  final from = at + 1;
  final covered = _covered(items[at].length, items, from, exact: false);
  if (covered != null) return covered;
  var count = 0;
  while (from + count < items.length) {
    final item = items[from + count];
    final turned = count > 0 && item.disc != items[from + count - 1].disc;
    final goesOn = (_movement(item.title) ?? 0) > 1;
    if (item.heading || (turned && !goesOn)) break;
    count++;
  }
  while (count > 1) {
    final title = items[from + count - 1].title;
    if (_movement(title) != null || opusAt(title) == null) break;
    count--;
  }
  return count;
}

/// Takes the numbers off a plain list's titles. They stay when they start
/// again under each work: there they are the movements'.
List<_Read> _stripNumbers(List<_Read> tracks) {
  for (var i = 1; i < tracks.length; i++) {
    final (a, b) = (tracks[i - 1], tracks[i]);
    if (a.disc == b.disc &&
        a.track.work != b.track.work &&
        _movement(b.track.title) == 1) {
      return tracks;
    }
  }
  return [
    for (final (:disc, :track) in tracks)
      (
        disc: disc,
        track: (
          title: _stripNumber(track.title, bare: false) ?? track.title,
          length: track.length,
          work: track.work,
        ),
      ),
  ];
}

/// The tracks by disc, in the order the list names the discs.
PastedList _byDisc(List<_Read> tracks, List<(int, String)> names) {
  final discs = <int?, PastedDisc>{};
  for (final (:disc, :track) in tracks) {
    if (track.title.isEmpty && track.length.isEmpty) continue;
    discs
        .putIfAbsent(
          disc,
          () => PastedDisc(
            disc,
            names.where((name) => name.$1 == disc).firstOrNull?.$2,
          ),
        )
        .tracks
        .add(track);
  }
  return PastedList(discs.values.toList());
}

final _mark = RegExp(r'^\s*(?:[)\-–—]|[.:](?!\d))\s*[-–—]*\s*');

/// [line] without its leading track number, when it has one: up to three
/// digits, then a mark (". ) - – — :" with spaces around it), or with [bare]
/// only a space. A line that is nothing but the number keeps it. "4:31" in
/// front is a length and "7.30" a time, not a number.
String? _stripNumber(String line, {required bool bare}) {
  final digits = _digits(line);
  if (digits == 0 || digits > 3) return null;
  final after = line.substring(digits);
  final marked = _mark.firstMatch(after);
  final String rest;
  if (marked != null) {
    rest = after.substring(marked.end);
  } else if (bare && after.trimLeft().length < after.length) {
    rest = after.trimLeft();
  } else {
    return null;
  }
  return rest.isEmpty ? null : rest;
}

final _length = RegExp(r'^\d{1,3}:\d{2}(?::\d{2})?$');
final _plain = RegExp(r'(?:^|\s)(\d[\d:]*)$');
final _bracketed = RegExp(r'[(\[]+(\d[\d:]*)\s*[)\]]$');
final _dash = RegExp(r'\s*[-–—]+$');

/// "4:31", "12:05", "1:02:03".
bool _isLength(String text) => _length.hasMatch(text);

/// The title and the length at the end of [line]: "4:31", "1:02:03", in
/// brackets or not, after a dash or not.
(String, String) _splitLength(String line) {
  final trimmed = line.trimRight();
  final match = _bracketed.firstMatch(trimmed) ?? _plain.firstMatch(trimmed);
  final length = match?[1];
  if (match == null || length == null || !_isLength(length)) {
    return (trimmed, '');
  }
  final title = trimmed
      .substring(0, match.start)
      .trimRight()
      .replaceFirst(_dash, '')
      .trimRight();
  return (title, length);
}
