import 'package:markstream/markstream_core.dart' show SourceSpan;

/// Locates spoken prose in the original message after Markdown and whitespace
/// are dropped by speech preparation.
class TtsSourceMatcher {
  TtsSourceMatcher(String source) : _source = _searchable(source);

  final ({String text, List<int> offsets}) _source;
  int? _lastChunkIndex;
  ({String text, List<int> offsets})? _normalizedChunk;
  int _chunkStart = -1;
  int _nextMatch = 0;
  final _matchedChunks = <int, int>{};
  static final _letters = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static ({String text, List<int> offsets}) _searchable(String value) {
    final text = StringBuffer();
    final offsets = <int>[];
    for (final hit in _letters.allMatches(value)) {
      text.write(value.substring(hit.start, hit.end));
      for (var i = hit.start; i < hit.end; i++) {
        offsets.add(i);
      }
    }
    return (text: text.toString(), offsets: offsets);
  }

  SourceSpan? locate(
    String chunk,
    int offset, {
    required int chunkIndex,
    required bool seekingBack,
  }) {
    if (_source.text.isEmpty) return null;
    if (seekingBack) {
      _nextMatch = 0;
      _lastChunkIndex = null;
    }
    if (_lastChunkIndex != chunkIndex) {
      _lastChunkIndex = chunkIndex;
      final normalized = _searchable(chunk);
      _normalizedChunk = normalized;
      _chunkStart =
          _matchedChunks[chunkIndex] ??
          (normalized.text.isEmpty
              ? -1
              : _source.text.indexOf(normalized.text, _nextMatch));
      if (_chunkStart >= 0) {
        _matchedChunks[chunkIndex] = _chunkStart;
        _nextMatch = _chunkStart + normalized.text.length;
      }
    }
    final normalized = _normalizedChunk!;
    if (normalized.text.isEmpty) return null;
    final index = normalized.offsets.indexWhere((value) => value >= offset);
    final current = index < 0 ? normalized.offsets.length - 1 : index;
    if (_chunkStart >= 0) {
      final at = _chunkStart + current;
      return SourceSpan(_source.offsets[at], _source.offsets[at] + 1);
    }

    // A chunk can join two separated excerpts. Match a short visible phrase
    // near the speech cursor, so it can still be found in a single paragraph.
    final start = (current - 3).clamp(0, normalized.text.length - 1);
    final end = (current + 7).clamp(start + 1, normalized.text.length);
    final phrase = normalized.text.substring(start, end);
    if (phrase.length < 3) return null;
    final nearby = (_nextMatch - 12).clamp(0, _source.text.length);
    final match = _source.text.indexOf(phrase, nearby);
    if (match < 0) return null;
    final at = match + current - start;
    _nextMatch = at;
    return SourceSpan(_source.offsets[at], _source.offsets[at] + 1);
  }
}
