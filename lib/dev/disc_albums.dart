import '../data/lookup/track_info.dart';
import '../data/models/entry.dart';
import '../data/models/entry_kind.dart';
import '../data/models/entry_status.dart';
import '../data/models/link_snapshot.dart';
import '../data/models/media_type.dart';
import '../data/models/online_matches.dart';
import '../data/models/released.dart';
import '../data/models/track.dart';
import '../features/entry/track_paste.dart';
import '../features/entry/tracks_form.dart';

/// The mockups' albums of several discs, the same the desktop shows. Dev and
/// tests only; they are not in the fixture.

/// Karajan's Beethoven (Entry › Details: album, multi-disc; Add and edit ›
/// Edit tracks): 13 discs from [list], the text of its Discogs page
/// (`test/fixtures/discogs_28162270.txt`), with two rated tracks.
Entry karajanBeethoven(String list) {
  final album = Entry(
    id: 'music/beethoven-karajan-berliner-philharmoniker',
    type: MediaType.music,
    kind: EntryKind.album,
    title: 'Beethoven: Complete Symphonies, Overtures & Concertos',
    creator: 'Herbert von Karajan',
    released: const Released(2011),
    status: EntryStatus.done,
    added: DateTime(2026, 12),
  );
  final form = TracksForm.of(album)..addPasted(parseTrackList(list));
  const ratings = {(1, '2. Larghetto'): 8, (2, '1. Allegro Con Brio'): 9};
  final (:tracks, :names) = form.saved();
  return album.copyWith(
    tracks: [
      for (final track in tracks)
        track.copyWith(rating: ratings[(track.disc, track.title)]),
    ],
    discNames: names,
  );
}

const _monster = [
  ('Bad Romance', 294),
  ('Alejandro', 274),
  ('Monster', 249),
  ('Speechless', 270),
  ('Dance in the Dark', 288),
  ('Telephone', 220),
  ('So Happy I Could Die', 235),
  ('Teeth', 223),
];

const _fame = [
  ('Just Dance', 242),
  ('LoveGame', 216),
  ('Paparazzi', 208),
  ('Poker Face', 237),
  ('I Like It Rough', 203),
  ('Eh, Eh (Nothing Else I Can Say)', 175),
  ('Starstruck', 217),
  ('Beautiful, Dirty, Rich', 172),
  ('The Fame', 222),
  ('Money Honey', 170),
  ('Boys Boys Boys', 200),
  ('Paper Gangsta', 263),
  ('Brown Eyes', 243),
  ('Summerboy', 253),
];

/// The Fame Monster as its owner saved it (Entry › Album match review, per
/// disc): its one disc entered by hand, without an online match.
/// [fameMonsterMatch] has a second disc, The Fame.
Entry fameMonster({Map<String, int> ratings = const {}}) => Entry(
  id: 'music/the-fame-monster-lady-gaga',
  type: MediaType.music,
  kind: EntryKind.album,
  title: 'The Fame Monster (Deluxe Edition)',
  creator: 'Lady Gaga',
  released: const Released(2009),
  status: EntryStatus.done,
  added: DateTime(2026, 12),
  tracks: [
    for (final (i, (title, seconds)) in _monster.indexed)
      Track(
        n: i + 1,
        title: title,
        length: minutesText(seconds),
        rating: ratings[title],
      ),
  ],
);

/// The id of the match and its 22 tracks.
const fameMonsterMatch = 'fake:album:the-fame-monster-deluxe';

final List<TrackInfo> fameMonsterTracks = [
  for (final (disc, tracks) in const [_monster, _fame].indexed)
    for (final (i, (title, seconds)) in tracks.indexed)
      TrackInfo(
        id: 'fake:track:fame-monster:${disc + 1}-${i + 1}',
        title: title,
        length: minutesText(seconds),
        disc: disc + 1,
      ),
];

/// A dead link of the album with its one disc, and the deluxe edition of two
/// as its replacement (Settings › Library data › Broken link, show details).
BrokenLink fameMonsterBroken(DateTime day) {
  LinkSnapshot of(String source, int discs) => LinkSnapshot(
    source: source,
    title: 'The Fame Monster',
    creator: 'Lady Gaga',
    released: const Released(2009),
    cover: 'fake://cover/square/$source',
    tracks: [
      for (final track in fameMonsterTracks)
        if (track.disc! <= discs)
          SeenTrack(
            title: track.title,
            length: track.length,
            disc: discs > 1 ? track.disc : null,
          ),
    ],
  );
  return BrokenLink(
    source: 'deezer:album:1',
    notFound: [day],
    lastSeen: of('deezer:album:1', 1),
    replacement: of('deezer:album:2', 2),
  );
}
