import 'dart:convert';

/// Removes the runner's marker lines from stderr, even when they arrive
/// split across chunks: the line in which the command's shell reports its
/// process id (read into [pid]), and sudo's password prompts (counted).
class MarkerFilter {
  MarkerFilter(String pidMarker, String? promptMarker)
    : _pidMarker = utf8.encode(pidMarker),
      _promptMarker = promptMarker == null ? null : utf8.encode(promptMarker);

  final List<int> _pidMarker;
  final List<int>? _promptMarker;
  final _pending = <int>[];

  /// The process id of the command's shell, once reported.
  int? pid;

  /// Returns the bytes to keep and how many prompts were found.
  (List<int>, int) feed(List<int> chunk) {
    if (pid != null && _promptMarker == null && _pending.isEmpty) return (chunk, 0);
    _pending.addAll(chunk);
    final keep = <int>[];
    final prompt = _promptMarker;
    var found = 0;
    var i = 0;
    while (i < _pending.length) {
      if (pid == null && _matchAt(_pidMarker, i)) {
        final end = _pending.indexOf(0x0a, i + _pidMarker.length);
        if (end < 0) break; // The rest of the line has not arrived yet.
        pid = int.tryParse(latin1.decode(_pending.sublist(i + _pidMarker.length, end)).trim()) ?? -1;
        i = end + 1;
        continue;
      }
      if (prompt != null && _matchAt(prompt, i)) {
        found++;
        i += prompt.length;
        continue;
      }
      // A marker cut off at the end of this chunk may complete with the next.
      if ((pid == null && _partialAt(_pidMarker, i)) || (prompt != null && _partialAt(prompt, i))) break;
      keep.add(_pending[i]);
      i++;
    }
    _pending.removeRange(0, i);
    return (keep, found);
  }

  /// What is left when the stream ends (a marker that never completed).
  List<int> flush() {
    final rest = List<int>.of(_pending);
    _pending.clear();
    return rest;
  }

  bool _matchAt(List<int> marker, int i) {
    if (i + marker.length > _pending.length) return false;
    for (var k = 0; k < marker.length; k++) {
      if (_pending[i + k] != marker[k]) return false;
    }
    return true;
  }

  bool _partialAt(List<int> marker, int i) {
    final rest = _pending.length - i;
    if (rest >= marker.length) return false;
    for (var k = 0; k < rest; k++) {
      if (_pending[i + k] != marker[k]) return false;
    }
    return true;
  }
}
