import 'dart:convert';

import 'models/online_matches.dart';

/// The one place `matches.json` text is produced (DESIGN.md section 8).
/// Canonical like `library.json` and the same bytes the desktop writes:
/// two-space indent, one trailing newline, `declined` before
/// `no_suggestions`, each only when it has rows, and the rows in the order
/// they came. A new file is `{"version": 1}`.
const _encoder = JsonEncoder.withIndent('  ');

/// Decodes [text]. Anything but version 1 in that shape is a
/// [FormatException] that names what is wrong, so nothing of the file is
/// ever dropped in silence; the caller leaves GitHub's file as it is.
OnlineMatches decodeMatches(String text) {
  final json = jsonDecode(text);
  if (json is! Map<String, Object?>) {
    throw const FormatException('matches.json is not a JSON object');
  }
  final version = json['version'];
  if (version == null) {
    throw const FormatException('matches.json has no version');
  }
  if (version != OnlineMatches.version) {
    throw FormatException('matches.json version $version is not supported');
  }
  final declined = json['declined'] ?? const <String, Object?>{};
  if (declined is! Map<String, Object?>) {
    throw const FormatException('matches.json: "declined" is not an object');
  }
  return OnlineMatches(
    declined: {
      for (final MapEntry(key: id, :value) in declined.entries)
        if (_ids(value, 'declined.$id') case final sources
            when sources.isNotEmpty)
          id: sources,
    },
    noSuggestions: _ids(json['no_suggestions'] ?? const [], 'no_suggestions'),
    others: {
      for (final MapEntry(:key, :value) in json.entries)
        if (!_known.contains(key)) key: value,
    },
  );
}

const _known = {'version', 'declined', 'no_suggestions'};

/// The list at [name], each id once.
List<String> _ids(Object? value, String name) {
  if (value is! List<Object?> || value.any((id) => id is! String)) {
    throw FormatException('matches.json: "$name" is not a list of ids');
  }
  return {...value.cast<String>()}.toList();
}

String encodeMatches(OnlineMatches matches) =>
    '${_encoder.convert(matches.toJson())}\n';

/// The text of a new file, and of a file that is not there.
final String emptyMatchesText = encodeMatches(OnlineMatches.none);
