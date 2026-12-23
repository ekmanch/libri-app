import '../../data/discs.dart';
import '../../data/models/entry.dart';
import '../../data/models/track.dart';
import 'track_paste.dart';

/// One track of the editor: what is typed, and what the track carries unseen,
/// so its rating follows it through a rename and a move.
class EditedTrack {
  EditedTrack(
    this.key, {
    this.title = '',
    this.length = '',
    this.id,
    this.rating,
  });

  final int key;
  String title;
  String length;
  final String? id;
  final int? rating;
}

/// Tracks that belong together: those of a work, under its heading, or those
/// under none ([work] is null).
class EditedWork {
  EditedWork(this.key, this.work);

  final int key;
  String? work;
  final tracks = <EditedTrack>[];
}

class EditedDisc {
  EditedDisc(this.key, {this.open = true});

  final int key;
  String name = '';
  bool open;
  final works = <EditedWork>[];

  Iterable<EditedTrack> get tracks => works.expand((work) => work.tracks);

  bool get isEmpty => works.isEmpty;

  /// The works that have tracks, in one short line.
  String? get worksText => worksLine([
    for (final work in works)
      for (final _ in work.tracks) work.work,
  ]);

  /// Its tracks as a line counts them: "8 tracks", "57:39".
  String get tracksCount => tracksText(tracks.length);
  String? get total => totalLength(tracks.map((track) => track.length));
}

/// A row of the editor's list. Its [key] stays its own through a move.
sealed class EditorRow {
  const EditorRow(this.disc);

  /// The place of its disc.
  final int disc;

  int get key;
}

final class DiscHeadRow extends EditorRow {
  const DiscHeadRow(super.disc, this.of);

  final EditedDisc of;

  @override
  int get key => of.key;
}

/// A work heading, or, with no title, the end of the work above it.
final class WorkHeadRow extends EditorRow {
  const WorkHeadRow(super.disc, this.of);

  final EditedWork of;

  @override
  int get key => of.key;
}

final class TrackRow extends EditorRow {
  const TrackRow(super.disc, this.work, this.of, this.number);

  final EditedWork work;
  final EditedTrack of;

  /// Its number on its disc.
  final int number;

  @override
  int get key => of.key;
}

/// What Entry › Edit tracks edits: an album's discs, their work headings and
/// tracks, and everything that moves them. The same rules as the desktop's
/// Tracks dialog (libri-kde `src/screens/entry/tracks.rs`), so a list saved by
/// either comes out alike.
class TracksForm {
  TracksForm._();

  /// The form on the album's stored tracks.
  factory TracksForm.of(Entry album) {
    final form = TracksForm._();
    final tracks = album.tracks ?? const <Track>[];
    final parts = splitDiscs(tracks.map((track) => track.disc));
    for (final (at, (number, places)) in parts.indexed) {
      final disc = form.addDisc(open: discStartsOpen(at + 1, parts.length))
        ..name = album.discNames?[number] ?? '';
      for (final track in places.map((place) => tracks[place])) {
        form._push(
          disc,
          EditedTrack(
            form._key(),
            title: track.title,
            length: track.length ?? '',
            id: track.id,
            rating: track.rating,
          ),
          track.work,
        );
      }
    }
    if (form.discs.isEmpty) form.addDisc();
    return form;
  }

  /// At least one. One alone is the album's whole list, without a heading
  /// row.
  final discs = <EditedDisc>[];

  var _lastKey = 0;
  int _key() => ++_lastKey;

  /// Whether the discs have heading rows.
  bool get several => discs.length > 1;

  bool get isEmpty => discs.every((disc) => disc.isEmpty);

  /// What Save stores: the tracks with a title in order, with their discs and
  /// works, and the discs' names. Discs without tracks are left out.
  ({List<Track> tracks, DiscNames? names}) saved() {
    final names = <int, String>{};
    final tracks = <Track>[];
    for (final (at, disc) in discs.indexed) {
      names[at + 1] = disc.name;
      for (final work in disc.works) {
        for (final track in work.tracks) {
          final title = track.title.trim();
          if (title.isEmpty) continue;
          final length = track.length.trim();
          tracks.add(
            Track(
              disc: at + 1,
              title: title,
              work: workHeading(work.work ?? ''),
              length: length.isEmpty ? null : length,
              id: track.id,
              rating: track.rating,
            ),
          );
        }
      }
    }
    final numbered = numberedTracks(tracks, names);
    return (tracks: numbered.tracks, names: numbered.names);
  }

  /// The list from top to bottom: the tracks of a closed disc are not in it.
  List<EditorRow> rows() => [
    for (final (at, disc) in discs.indexed) ...[
      if (several) DiscHeadRow(at, disc),
      if (disc.open || !several) ..._rowsOf(at, disc),
    ],
  ];

  static Iterable<EditorRow> _rowsOf(int at, EditedDisc disc) sync* {
    var number = 0;
    for (final (i, work) in disc.works.indexed) {
      if (work.work != null || i > 0) yield WorkHeadRow(at, work);
      for (final track in work.tracks) {
        yield TrackRow(at, work, track, ++number);
      }
    }
  }

  EditedDisc addDisc({bool open = true}) {
    final disc = EditedDisc(_key(), open: open);
    discs.add(disc);
    return disc;
  }

  /// Takes [disc] out and says where it was, for [putBack]. The last one
  /// stays.
  int? removeDisc(EditedDisc disc) {
    final at = discs.indexOf(disc);
    if (at < 0 || !several) return null;
    discs.removeAt(at);
    return at;
  }

  void putBack(EditedDisc disc, int at) =>
      discs.insert(at.clamp(0, discs.length), disc);

  /// Adds a track at the end of [disc], under its last work.
  EditedTrack addTrack(
    EditedDisc disc, {
    required String title,
    String length = '',
  }) {
    final track = EditedTrack(_key(), title: title, length: length);
    if (disc.works.isEmpty) disc.works.add(EditedWork(_key(), null));
    disc.works.last.tracks.add(track);
    return track;
  }

  void removeTrack(EditedTrack track) {
    for (final disc in discs) {
      for (final work in disc.works) {
        work.tracks.remove(track);
      }
    }
    _tidy();
  }

  /// A new heading at the end of [disc]; one without a title is none.
  EditedWork? addWork(EditedDisc disc, String title) {
    final heading = workHeading(title);
    if (heading == null) return null;
    final work = EditedWork(_key(), heading);
    disc.works.add(work);
    return work;
  }

  /// Another title for a heading; an empty one takes it away.
  void renameWork(EditedWork work, String title) {
    work.work = workHeading(title);
    _tidy();
  }

  /// The heading goes and its tracks stay, under none.
  void removeWork(EditedWork work) => renameWork(work, '');

  /// The headings of a disc, for the picker of a track's.
  static List<EditedWork> headingsOf(EditedDisc disc) => [
    for (final work in disc.works)
      if (work.work != null) work,
  ];

  /// Puts [track] under another heading of its disc, or under none (null): to
  /// the nearest place that is so.
  void setWork(EditedTrack track, EditedWork? heading) {
    for (final disc in discs) {
      final from = disc.works.indexWhere((w) => w.tracks.contains(track));
      if (from < 0) continue;
      final work = disc.works[from];
      if (work == heading || (heading == null && work.work == null)) return;
      if (heading != null) {
        final to = disc.works.indexOf(heading);
        if (to < 0) return;
        work.tracks.remove(track);
        heading.tracks.insert(to < from ? heading.tracks.length : 0, track);
      } else {
        final first = work.tracks.first == track;
        final last = work.tracks.last == track;
        work.tracks.remove(track);
        // Before its work when it was the first of it, else after it.
        disc.works.insert(
          first && !last ? from : from + 1,
          EditedWork(_key(), null)..tracks.add(track),
        );
      }
      return _tidy();
    }
  }

  /// Moves the row at [from] of [rows] to [to], its place once it is taken
  /// out: a track within its disc or to another, a work heading with its
  /// tracks, or a whole disc.
  void move(int from, int to) {
    if (from == to) return;
    final rows = this.rows();
    final row = rows.removeAt(from);
    final above = to == 0 ? null : rows[to - 1];
    switch (row) {
      case TrackRow(:final work, of: final track):
        // Over the first disc's heading row is on the first disc still.
        final (group, at) = _trackPlace(above);
        // Its own place may be one less by the time it is put there.
        final before = group == work && group.tracks.indexOf(track) < at;
        work.tracks.remove(track);
        group.tracks.insert(before ? at - 1 : at, track);
      case WorkHeadRow(of: final work):
        if (above case TrackRow(work: final own) when own == work) return;
        _moveWork(work, row.disc, above);
      case DiscHeadRow(of: final disc):
        if (above == null) {
          discs
            ..remove(disc)
            ..insert(0, disc);
        } else {
          final target = discs[above.disc];
          if (target == disc) return;
          final on = [
            for (final row in rows)
              if (row.disc == above.disc) row.key,
          ];
          discs.remove(disc);
          final at = discs.indexOf(target);
          final upper = on.indexOf(above.key) * 2 < on.length - 1;
          discs.insert(upper ? at : at + 1, disc);
        }
    }
    _tidy();
  }

  /// The work and the place in it for a track dropped under [above].
  (EditedWork, int) _trackPlace(EditorRow? above) {
    switch (above) {
      case TrackRow(:final work, :final of):
        return (work, work.tracks.indexOf(of) + 1);
      case WorkHeadRow(:final of):
        return (of, 0);
      case DiscHeadRow(:final of) when !of.open:
        // Onto a closed disc: to its end, and opened, so the track is seen
        // to be there.
        of.open = true;
        if (of.works.isEmpty) of.works.add(EditedWork(_key(), null));
        return (of.works.last, of.works.last.tracks.length);
      case DiscHeadRow() || null:
        final disc = discs[above?.disc ?? 0];
        if (disc.works.isEmpty || disc.works.first.work != null) {
          disc.works.insert(0, EditedWork(_key(), null));
        }
        return (disc.works.first, 0);
    }
  }

  /// A work goes between two others, the nearest place to where it was
  /// dropped: the tracks of one are never split by another.
  void _moveWork(EditedWork work, int from, EditorRow? above) {
    final disc = discs[above?.disc ?? 0];
    final int at;
    switch (above) {
      case TrackRow(work: final other, :final of):
        discs[from].works.remove(work);
        final upper = (other.tracks.indexOf(of) + 1) * 2 < other.tracks.length;
        at = disc.works.indexOf(other) + (upper ? 0 : 1);
      case WorkHeadRow(of: final other):
        discs[from].works.remove(work);
        at = disc.works.indexOf(other) + (other.tracks.isEmpty ? 1 : 0);
      case DiscHeadRow(:final of) when !of.open:
        of.open = true;
        discs[from].works.remove(work);
        at = disc.works.length;
      case DiscHeadRow() || null:
        discs[from].works.remove(work);
        at = 0;
    }
    disc.works.insert(at, work);
  }

  /// Adds a pasted list: a disc it names goes to the form's disc of that
  /// number, new ones after the last; tracks without a disc to the last.
  void addPasted(PastedList pasted) {
    final known = discs.length;
    final lists = [...pasted.discs];
    // Stable, as the desktop's sort is.
    final order = [for (var i = 0; i < lists.length; i++) i]
      ..sort((a, b) {
        final by = (lists[a].number ?? 0).compareTo(lists[b].number ?? 0);
        return by != 0 ? by : a.compareTo(b);
      });
    for (final list in order.map((i) => lists[i])) {
      final number = list.number;
      final at = number == null
          ? known - 1
          : (number - 1).clamp(0, discs.length);
      if (at == discs.length) addDisc();
      final disc = discs[at];
      if (list.name case final name? when disc.name.trim().isEmpty) {
        disc.name = name;
      }
      for (final track in list.tracks) {
        _push(
          disc,
          EditedTrack(_key(), title: track.title, length: track.length),
          track.work,
        );
      }
    }
    for (var at = known; at < discs.length; at++) {
      discs[at].open = discStartsOpen(at + 1, discs.length);
    }
  }

  /// Adds [track] at the end of [disc], under [work]: with a heading of its
  /// own when the one above is another.
  void _push(EditedDisc disc, EditedTrack track, String? work) {
    if (disc.works.isEmpty || disc.works.last.work != work) {
      disc.works.add(EditedWork(_key(), work));
    }
    disc.works.last.tracks.add(track);
  }

  /// Tracks under no heading that follow each other are together, and there
  /// is no place for them where there are none.
  void _tidy() {
    for (final disc in discs) {
      final works = [...disc.works];
      disc.works.clear();
      for (final work in works) {
        if (work.work == null && work.tracks.isEmpty) continue;
        final last = disc.works.lastOrNull;
        if (work.work == null && last != null && last.work == null) {
          last.tracks.addAll(work.tracks);
        } else {
          disc.works.add(work);
        }
      }
    }
  }
}
