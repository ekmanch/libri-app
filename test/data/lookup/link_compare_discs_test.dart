import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/link_compare.dart';
import 'package:library_app/data/models/link_snapshot.dart';
import 'package:library_app/data/models/media_type.dart';
import 'package:library_app/data/models/released.dart';
import 'package:library_app/dev/disc_albums.dart';

/// Settings › Library data › Broken link, for albums of several discs: the
/// same compare as an album's match.
void main() {
  LinkSnapshot of(List<SeenTrack> tracks) => LinkSnapshot(
    source: 'deezer:album:1',
    title: 'The Fame Monster',
    creator: 'Lady Gaga',
    released: const Released(2009),
    tracks: tracks,
  );

  final deluxe = of([
    for (final track in fameMonsterTracks)
      SeenTrack(title: track.title, length: track.length, disc: track.disc),
  ]);
  final plain = of([
    for (final track in fameMonster().tracks!)
      SeenTrack(title: track.title, length: track.length),
  ]);

  List<String> lines(LinkSnapshot last, LinkSnapshot their) => [
    for (final line in linkDetails(
      last,
      their,
      MediaType.music,
      day: (day) => '$day',
    ))
      switch (line) {
        DiscLine(:final number, :final aside, :final only) =>
          'Disc $number: $aside${only == null ? '' : ' (${only.name})'}',
        ItemLine(:final number, :final title, :final only) =>
          '$number $title${only == null ? '' : ' (${only.name})'}',
        MatchingLine(:final count) => '… $count',
        _ => '$line',
      },
  ];

  test('a replacement with a disc more says so and lists it after', () {
    expect(
      linkEvidence(fameMonster(), plain, deluxe),
      contains(
        'Disc 1: 8 of 8 tracks match. Disc 2 is only in the replacement.',
      ),
    );
    final said = lines(plain, deluxe);
    expect(said.first, 'Disc 1: 8 tracks · 34:13');
    final second = said.indexOf('Disc 2: 14 tracks · 50:21 (replacement)');
    expect(second, greaterThan(0));
    expect(said[second + 1], '1 Just Dance (replacement)');
    expect(said, hasLength(second + 15));
  });

  test('a disc the replacement lacks is only on the old link', () {
    expect(
      linkEvidence(fameMonster(), deluxe, plain),
      contains('Disc 2 isn’t in the replacement.'),
    );
    final said = lines(deluxe, plain);
    expect(
      said.where((line) => line.startsWith('Disc 2')).single,
      endsWith('(oldLink)'),
    );
  });

  test('one that says how many discs marks the difference', () {
    final facts = factLines(deluxe, plain).expand((line) => line).toList();
    expect(
      facts.where((run) => run.text.contains('2 discs')).single.differs,
      isTrue,
    );
    expect(
      factLines(plain, plain).expand((line) => line).map((run) => run.text),
      everyElement(isNot(contains('disc'))),
    );
  });

  test('the same discs on both have headings and nothing marked', () {
    final said = lines(deluxe, deluxe);
    expect(said.where((line) => line.startsWith('Disc')), hasLength(2));
    expect(
      said.where((line) => line.contains('(')).toList(),
      everyElement(startsWith('6 Eh, Eh')),
    );
  });
}
