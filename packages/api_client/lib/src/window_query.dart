/// The `from` / `to` query of a board narrowed to a kickoff window, sent as
/// UTC instants; null when neither is given. The season's fixture board and a
/// friends' group's month board (sqd07) both send this one.
Map<String, String>? kickoffWindowParams(DateTime? fromUtc, DateTime? toUtc) {
  final query = <String, String>{
    if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
    if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
  };
  return query.isEmpty ? null : query;
}
