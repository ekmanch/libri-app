/// The place in a list a review screen goes through one row at a time
/// (Settings › Library data › Suggestions, Broken link): after an answer the
/// row that follows takes the answered one's place, and both ends meet.
class RowPager {
  String? _id;
  int _at = 0;

  /// The place of the row shown among [ids]; null when none is left.
  int? placeIn(List<String> ids) {
    if (ids.isEmpty) return null;
    final known = _id == null ? -1 : ids.indexOf(_id!);
    // Gone: the one after it has its place now, the first after the last.
    _at = known >= 0 ? known : (_at < ids.length ? _at : 0);
    _id = ids[_at];
    return _at;
  }

  /// Goes [step] rows on.
  void move(List<String> ids, int step) {
    final at = placeIn(ids);
    if (at != null) _id = ids[(at + step) % ids.length];
  }
}
