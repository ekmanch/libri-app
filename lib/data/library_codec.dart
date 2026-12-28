import 'dart:convert';

import 'models/entry.dart';
import 'models/library.dart';
import 'models/plan.dart';
import 'models/tag_category.dart';

/// The one place `library.json` text is produced.
///
/// The output is canonical so that a save produces a minimal git diff:
/// two-space indent, one trailing newline, keys in model declaration order,
/// tag categories in [TagCategory] order, entries and plans in the order
/// they are stored. Decoding then encoding a canonical file gives back the
/// same bytes.
const _encoder = JsonEncoder.withIndent('  ');

/// Decodes [text]. A file whose tag categories are out of order (one the
/// app wrote before it kept them in order) comes back in order, so the
/// screens list the groups right and the next save moves the group.
///
/// `null` is a missing key and `8.0` is 8. A value that cannot be right,
/// such as a day that does not exist or half a season, is never changed
/// silently: it is a [FormatException] that names the entry or the plan it
/// is in. The desktop reads the same (`src/model/codec.rs`); both run
/// `library_edges.json`.
Library decodeLibrary(String text) {
  final json = jsonDecode(text);
  if (json is! Map<String, Object?>) {
    throw const FormatException('The file is not a JSON object');
  }
  _checkNumbers(json);
  try {
    return _inCategoryOrder(Library.fromJson(json));
  } on Object catch (e) {
    _nameTheRow(json['entries'], 'entries', 'title', Entry.fromJson);
    _nameTheRow(json['plans'], 'plans', 'name', Plan.fromJson);
    throw FormatException(_reason(e));
  }
}

/// Throws for the first of [rows] that [read] refuses, with its name.
void _nameTheRow(
  Object? rows,
  String key,
  String name,
  Object Function(Map<String, Object?>) read,
) {
  if (rows is! List) return;
  for (final (at, row) in rows.indexed) {
    try {
      read(row as Map<String, Object?>);
    } on Object catch (e) {
      throw FormatException('${_nameOf(row, key, name, at)}: ${_reason(e)}');
    }
  }
}

String _nameOf(Object? row, String key, String name, int at) {
  if (row is Map) {
    if (row[name] case final String known) return known;
    if (row['id'] case final String id) return id;
  }
  return 'number ${at + 1} in $key';
}

String _reason(Object error) =>
    error is FormatException ? error.message : '$error';

/// The keys of `library.json` that hold a whole number.
const _numbers = {'rating', 'pages', 'number', 'disc', 'n', 'season', 'year'};

/// The generated code cuts 8.5 down to 8 without a word; here it is refused.
void _checkNumbers(Map<String, Object?> json) {
  for (final (key, name) in const [('entries', 'title'), ('plans', 'name')]) {
    final rows = json[key];
    if (rows is! List) continue;
    for (final (at, row) in rows.indexed) {
      if (_fraction(row) case final number?) {
        throw FormatException(
          '${_nameOf(row, key, name, at)}: Not a whole number: $number',
        );
      }
    }
  }
}

num? _fraction(Object? json) {
  if (json is List) {
    for (final value in json) {
      if (_fraction(value) case final number?) return number;
    }
  } else if (json is Map) {
    for (final MapEntry(:key, :value) in json.entries) {
      if (value is double) {
        if (_numbers.contains(key) && value != value.truncateToDouble()) {
          return value;
        }
      } else if (value is Map || value is List) {
        if (_fraction(value) case final number?) return number;
      }
    }
  }
  return null;
}

String encodeLibrary(Library library) =>
    '${_encoder.convert(_inCategoryOrder(library).toJson())}\n';

Library _inCategoryOrder(Library library) {
  final ordered = Library.tagsInCategoryOrder(library.tags);
  if (ordered.keys.toList().toString() ==
      library.tags.keys.toList().toString()) {
    return library;
  }
  return library.copyWith(tags: ordered);
}
