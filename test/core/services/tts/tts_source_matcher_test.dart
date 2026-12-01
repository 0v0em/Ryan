import 'package:Kelivo/core/services/tts/tts_source_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'spoken cursor locates the current passage across Markdown and paragraphs',
    () {
      const source = '第一段。\n\n**第二段**仍然可朗读。';
      final matcher = TtsSourceMatcher(source);
      final span = matcher.locate(
        '第一段。 第二段仍然可朗读。',
        5,
        chunkIndex: 0,
        seekingBack: false,
      )!;
      expect(span.start, source.indexOf('第', 1));
      final first = matcher.locate(
        '第一段。',
        0,
        chunkIndex: 0,
        seekingBack: true,
      )!;
      expect(first.start, 0);
    },
  );
}
