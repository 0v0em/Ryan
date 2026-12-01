import 'package:flutter_test/flutter_test.dart';
import 'package:ryan/core/database/extension_entity_store.dart';
import 'package:ryan/core/database/saved_article_store.dart';
import 'package:ryan/core/models/chat_message.dart';

import '../../support/business_test_harness.dart';

ChatMessage _message(String id, String content, {String role = 'assistant'}) =>
    ChatMessage(
      id: id,
      role: role,
      content: content,
      conversationId: 'conversation',
    );

void main() {
  test('continuations merge in reading order even when saved first', () async {
    final harness = await createBusinessTestHarness();
    final store = SavedArticleStore(ExtensionEntityStore(harness.database));
    final first = _message('first', '# 原有标题\n\n第一段。');
    final prompt = _message('prompt', '请继续写下一段', role: 'user');
    final continuation = _message('second', '# 原有标题\n\n第二段。');
    final unrelated = _message('third', '这是一篇新文章。这里是正文。');
    final source = SavedArticleStore.continuationSource([
      first,
      prompt,
      continuation,
    ], 2);
    expect(source, 'first');
    expect(
      SavedArticleStore.continuationSource([
        first,
        _message('p', '解释下面的内容', role: 'user'),
        unrelated,
      ], 2),
      isNull,
    );

    await store.save(
      continuation,
      fallbackTitle: 'Untitled',
      continuationOf: source,
    );
    await store.save(first, fallbackTitle: 'Untitled');
    await store.save(unrelated, fallbackTitle: 'Untitled');
    await store.save(first, fallbackTitle: 'Untitled');

    final articles = await store.watch().first;
    expect(articles, hasLength(2));
    final merged = articles.singleWhere((article) => article.id == 'first');
    expect(merged.title, '原有标题');
    expect(merged.markdown, '第一段。\n\n第二段。');
    expect(
      articles.singleWhere((article) => article.id == 'third').title,
      '这是一篇新文章',
    );
  });
}
