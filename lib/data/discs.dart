/// Albums of more than one disc, and the work headings of classical music
/// (DESIGN.md section 5, "Albums of several discs, and work headings"): how a
/// track list is numbered as it is stored, its discs and works as the screens
/// list them, and the short words for a disc's works. Pure, and the desktop's
/// rules (libri-kde `src/discs.rs`), which must not differ: both apps write the
/// same file.
library;

import 'models/link_snapshot.dart';
import 'models/track.dart';

/// The names of an album's discs, by number: "Bonus tracks" on disc 2.
typedef DiscNames = Map<int, String>;

/// A track list as `library.json` holds it. The discs run from 1 without a gap
/// (an empty one is gone, and the names follow their discs), each numbers its
/// own tracks from 1, and one disc alone is not written, nor is its name. A
/// blank work heading is none.
({List<Track> tracks, DiscNames? names}) numberedTracks(
  Iterable<Track> tracks, [
  DiscNames names = const {},
]) {
  final all = tracks.toList();
  final parts = splitDiscs(all.map((track) => track.disc));
  final several = parts.length > 1;
  final list = <Track>[];
  final kept = <int, String>{};
  for (final (i, (was, places)) in parts.indexed) {
    final name = names[was]?.trim() ?? '';
    if (several && name.isNotEmpty) kept[i + 1] = name;
    for (final (n, place) in places.indexed) {
      final track = all[place];
      list.add(
        track.copyWith(
          disc: several ? i + 1 : null,
          n: n + 1,
          work: workHeading(track.work),
        ),
      );
    }
  }
  return (tracks: list, names: kept.isEmpty ? null : kept);
}

/// A work heading as it is stored, none for a blank one.
String? workHeading(String? text) {
  final trimmed = text?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// The places in [discs] (each track's disc, in list order) by disc, in disc
/// order: one part, disc 1, for a list without discs.
List<(int disc, List<int> places)> splitDiscs(Iterable<int?> discs) {
  final parts = <int, List<int>>{};
  for (final (place, disc) in discs.indexed) {
    (parts[disc ?? 1] ??= []).add(place);
  }
  return [for (final disc in parts.keys.toList()..sort()) (disc, parts[disc]!)];
}

/// The discs a catalog gave the tracks of an album (Deezer's `disk_number`,
/// Apple's `discNumber`) as the app keeps them: from 1 without a gap on every
/// track, or on none when they are all on one.
List<int?> toldDiscs(List<int?> discs) {
  final parts = splitDiscs(discs);
  if (parts.length < 2) return List.filled(discs.length, null);
  final rank = {for (final (i, (disc, _)) in parts.indexed) disc: i + 1};
  return [for (final disc in discs) rank[disc ?? 1]];
}

/// How many discs a list is on; an empty one is on one.
int discCount(Iterable<int?> discs) {
  final count = splitDiscs(discs).length;
  return count == 0 ? 1 : count;
}

/// Whether a disc of an album of [discs] starts open in a list: two both do,
/// of more only the first.
bool discStartsOpen(int disc, int discs) => discs <= 2 || disc == 1;

/// The time of [lengths] together ("57:39", "75:00"), or none while one of
/// them is not known: a sum of some of them would read as the whole.
String? totalLength(Iterable<String?> lengths) {
  var sum = 0;
  for (final length in lengths) {
    final seconds = secondsOf(length);
    if (seconds == null) return null;
    sum += seconds;
  }
  return sum > 0 ? minutesText(sum) : null;
}

/// "8 tracks", "1 track".
String tracksText(int count) => countOf(count, 'track');

/// "2 discs", "1 disc".
String discsText(int count) => countOf(count, 'disc');

/// "8 tracks · 34:13" for tracks of these lengths.
String tracksAndTotal(Iterable<String?> lengths) =>
    [tracksText(lengths.length), ?totalLength(lengths)].join(' · ');

String countOf(int count, String one) => '$count $one${count == 1 ? '' : 's'}';

/// Tracks in a row with the same work, or in a row without one.
typedef WorkGroup = ({int start, int end, String? work});

/// The groups of a disc's tracks, by their works in order: where each starts
/// and ends (not included), and its work.
List<WorkGroup> workGroups(Iterable<String?> works) {
  final groups = <WorkGroup>[];
  for (final (place, work) in works.indexed) {
    if (groups.isNotEmpty && groups.last.work == work) {
      groups.last = (start: groups.last.start, end: place + 1, work: work);
    } else {
      groups.add((start: place, end: place + 1, work: work));
    }
  }
  return groups;
}

/// The works of a disc in one line, short: "Symphonies No. 3, No. 8",
/// "Symphony No. 9", "Concertos For Piano And Orchestra No. 2, No. 4". The
/// key and the opus number are left out, and works that differ only in their
/// number share their name. None for a disc without work headings. [works]
/// is each track's.
String? worksLine(Iterable<String?> works) {
  final named = <(String, List<String>)>[];
  for (final group in workGroups(works)) {
    final work = group.work;
    if (work == null) continue;
    final short = _shortWork(work);
    final at = short.lastIndexOf(' No. ');
    final name = at < 0 ? short : short.substring(0, at);
    final number = at < 0 ? null : short.substring(at + 1);
    final same = number == null
        ? null
        : named
              .where(
                (other) =>
                    other.$2.isNotEmpty &&
                    asciiLower(other.$1) == asciiLower(name),
              )
              .firstOrNull;
    if (same != null) {
      same.$2.add(number!);
    } else {
      named.add((name, [?number]));
    }
  }
  final line = [
    for (final (name, numbers) in named)
      switch (numbers.length) {
        0 => name,
        1 => '$name ${numbers.single}',
        _ => '${_plural(name)} ${numbers.join(', ')}',
      },
  ].join(', ');
  return line.isEmpty ? null : line;
}

/// [text] with A to Z in lower case and nothing else changed, so a place in
/// one is the same place in the other.
String asciiLower(String text) =>
    text.replaceAllMapped(RegExp('[A-Z]+'), (match) => match[0]!.toLowerCase());

final _letter = RegExp(r'\p{Alphabetic}', unicode: true);
final _word = RegExp(r'[\p{Alphabetic}\p{N}]+', unicode: true);

/// A work's name without its key, opus number and nickname: "Symphony No. 3
/// In E Flat Major, Op. 55 "Eroica"" is "Symphony No. 3".
String _shortWork(String text) {
  final work = text.trim();
  final lower = asciiLower(work);
  var end = work.length;
  // " in E flat major": the key is a letter and at most one word more.
  for (final match in ' in '.allMatches(lower)) {
    // "D-Minor" is two words here too.
    final words = lower
        .substring(match.end)
        .split(RegExp(r'[\s-]'))
        .where((word) => word.isNotEmpty)
        .take(3)
        .toList();
    if (words.isEmpty) continue;
    final key = words.first;
    final isKey =
        'abcdefgh'.contains(key[0]) &&
        (key.length == 1 || !_letter.hasMatch(key[1])) &&
        words
            .skip(1)
            .any(
              (word) => word.startsWith('major') || word.startsWith('minor'),
            );
    if (isKey && match.start < end) end = match.start;
  }
  if (opusAt(work) case final at? when at < end) end = at;
  final short = work.substring(0, end).replaceFirst(RegExp(r'[, \-–(]+$'), '');
  return short.isEmpty ? work : short;
}

const _opusMarks = {'op', 'woo', 'bwv', 'kv', 'k', 'hob', 'rv', 'd', 'hwv'};

/// Where a title names its place in a catalog of works ("Op. 21", "WoO 1",
/// "BWV 1007", "K. 550"), which only a work has, not a movement.
int? opusAt(String title) {
  final digit = RegExp('[0-9]');
  final words = _word.allMatches(title).toList();
  for (final (place, match) in words.indexed) {
    final word = asciiLower(match[0]!);
    // "Op.21" is two words here, "Op21" one.
    final digitAt = word.indexOf(digit);
    if (digitAt > 1 && _opusMarks.contains(word.substring(0, digitAt))) {
      return match.start;
    }
    if (!_opusMarks.contains(word) || place + 1 == words.length) continue;
    final next = words[place + 1];
    final between = title.substring(match.end, next.start);
    // A single letter needs its dot ("K. 550"), or it is any letter.
    if ((next[0]!.startsWith(digit) || word == 'hob') &&
        !between.contains(RegExp('[^. ]')) &&
        (word.length > 1 || between.startsWith('.'))) {
      return match.start;
    }
  }
  return null;
}

/// "Symphony" as "Symphonies", "Concerto For Piano" as "Concertos For Piano":
/// the first word, or the one before " For ", in the plural.
String _plural(String name) {
  final lower = asciiLower(name);
  var head = name.length;
  for (final word in const [' for ', ' in ', ' to ']) {
    final at = lower.indexOf(word);
    if (at >= 0 && at < head) head = at;
  }
  final noun = name.substring(0, head);
  final rest = name.substring(head);
  final ends = asciiLower(noun);
  if (ends.isEmpty ||
      ends.endsWith('s') ||
      noun.codeUnits.any((unit) => unit > 127)) {
    return name;
  }
  if (ends.endsWith('y') && !RegExp(r'[aeou]y$').hasMatch(ends)) {
    return '${noun.substring(0, noun.length - 1)}ies$rest';
  }
  return '${noun}s$rest';
}

/// "Disc 2", or "Disc 2 · Bonus tracks" for one with a name.
String discTitle(int disc, [String? name]) {
  final named = name?.trim() ?? '';
  return named.isEmpty ? 'Disc $disc' : 'Disc $disc · $named';
}
