import 'dart:convert';

import 'models/day.dart';
import 'models/online_matches.dart';

/// The one place `matches.json` text is produced (DESIGN.md section 8).
/// Canonical like `library.json` and the same bytes the desktop writes:
/// two-space indent, one trailing newline, the lists in the order of [_known],
/// each only when it has rows, and the rows in the order they came. A new
/// file is `{"version": 1}`.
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
  return OnlineMatches(
    declined: {
      for (final MapEntry(key: id, :value) in _object(json, 'declined').entries)
        if (_ids(value, 'declined.$id') case final sources
            when sources.isNotEmpty)
          id: sources,
    },
    noSuggestions: _ids(json['no_suggestions'] ?? const [], 'no_suggestions'),
    since: _rows(json, 'since', tryDay),
    suggestions: _rows(json, 'suggestions', Suggestion.fromJson),
    broken: _rows(json, 'broken', BrokenLink.fromJson),
    relinked: _rows(json, 'relinked', Relinked.fromJson),
    kept: _rows(json, 'kept', (row) => row is String ? row : null),
    others: {
      for (final MapEntry(:key, :value) in json.entries)
        if (!_known.contains(key)) key: value,
    },
  );
}

const _known = {
  'version',
  'declined',
  'no_suggestions',
  'since',
  'suggestions',
  'broken',
  'relinked',
  'kept',
};

/// The object at [key], empty when it is not there.
Map<String, Object?> _object(Map<String, Object?> json, String key) {
  final rows = json[key] ?? const <String, Object?>{};
  if (rows is! Map<String, Object?>) {
    throw FormatException('matches.json: "$key" is not an object');
  }
  return rows;
}

/// The rows at [key], each read by [read], which gives null for one that is
/// none.
Map<String, T> _rows<T extends Object>(
  Map<String, Object?> json,
  String key,
  T? Function(Object? row) read,
) => {
  for (final MapEntry(key: id, value: row) in _object(json, key).entries)
    id:
        read(row) ??
        (throw FormatException('matches.json: "$key.$id" is not a row of it')),
};

/// The list at [name], each id once.
List<String> _ids(Object? value, String name) {
  if (value is! List<Object?> ||
      value.any((id) => id is! String || id.isEmpty)) {
    throw FormatException('matches.json: "$name" is not a list of ids');
  }
  return {...value.cast<String>()}.toList();
}

String encodeMatches(OnlineMatches matches) =>
    '${_encoder.convert(matches.toJson())}\n';

/// The text of a new file, and of a file that is not there.
final String emptyMatchesText = encodeMatches(OnlineMatches.none);
