import 'package:flutter_test/flutter_test.dart';
import 'package:library_app/data/lookup/text_clean.dart';

void main() {
  test('stripHtml drops tags, keeps breaks and decodes entities', () {
    expect(
      stripHtml(
        '<p>A biker gang &amp; a <i>secret</i> project.<br>Neo-Tokyo.</p>'
        '<p>Based on the manga &quot;Akira&quot;&#39;s first arc.</p>',
      ),
      'A biker gang & a secret project.\nNeo-Tokyo.\n\n'
      'Based on the manga "Akira"\'s first arc.',
    );
    expect(stripHtml('  plain   text  '), 'plain text');
    expect(stripHtml('a<br/><br/><br/>b'), 'a\n\nb');
    expect(stripHtml('&#233;t&eacute;'), 'ét&eacute;');
    // Apple Books writes a hex entity for its non-breaking spaces.
    expect(
      stripHtml('<i>Shogun</i>&#xa0;and <i>King Rat</i>'),
      'Shogun and King Rat',
    );
  });

  test('sameTitle ignores case, punctuation, diacritics and a leading The', () {
    expect(sameTitle("Salem's Lot", 'Salems lot'), isTrue);
    expect(sameTitle('The Mummy', 'Mummy'), isTrue);
    expect(sameTitle('Blade Runner 2049', 'Blade Runner'), isFalse);
    expect(sameTitle('WALL·E', 'Wall-E'), isTrue);
    expect(sameTitle('Dune', 'Dune: Part Two'), isFalse);
  });

  test('sameLooseTitle sets a dated note on a mix aside', () {
    expect(sameLooseTitle('Yesterday - 2009 Stereo Mix', 'Yesterday'), isTrue);
    expect(sameLooseTitle('Yesterday - 2009 Remaster', 'Yesterday'), isTrue);
    expect(sameLooseTitle('Yesterday - 2009 Demo', 'Yesterday'), isFalse);
  });

  test('withoutEditionNote cuts an edition note at the end of a title', () {
    const cases = {
      'The Green Mile 30 Year Anniversary': 'The Green Mile',
      'Carrie - Deluxe Edition': 'Carrie',
      'It, The 25th Anniversary Edition': 'It',
      'Dracula Collector’s Edition': 'Dracula',
      'The Illustrated Man Anniversary Edition': 'The Illustrated Man',
      // No note, or nothing but one.
      'The Illustrated Man': 'The Illustrated Man',
      'Brave New World': 'Brave New World',
      'The Special Edition': 'The Special Edition',
      '1984': '1984',
      'Dune Messiah': 'Dune Messiah',
    };
    for (final MapEntry(key: title, value: without) in cases.entries) {
      expect(withoutEditionNote(title), without, reason: title);
    }
  });

  test('scriptOf names the script most letters are in', () {
    expect(scriptOf('Berserk 43'), 'latin');
    expect(scriptOf('Shōgun'), 'latin');
    expect(scriptOf('ベルセルク 43'), 'cjk');
    expect(scriptOf('三浦建太郎'), 'cjk');
    expect(scriptOf('Война и мир'), 'cyrillic');
    expect(scriptOf('43'), isNull);
    expect(otherScript('ベルセルク 43', 'Berserk 43'), isTrue);
    expect(otherScript('Berserk, Vol. 43', 'Berserk 43'), isFalse);
    expect(otherScript('43', 'Berserk 43'), isFalse);
  });
}
