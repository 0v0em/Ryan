import '../models/chat_message.dart';
import 'extension_entity_store.dart';

class SavedArticle {
  const SavedArticle({
    required this.id,
    required this.title,
    required this.markdown,
  });

  final String id;
  final String title;
  final String markdown;
}

class SavedArticleStore {
  const SavedArticleStore(this._store);

  static const _kind = 'savedArticle';
  final ExtensionEntityStore _store;

  static final _title = RegExp(
    r'^(?:#{1,6}[ \t]+(.+?)\s*#*|(?:标题|title)\s*[:：]\s*(.+)|'
    r'《([^》]+)》|\*\*(.+?)\*\*|__(.+?)__)$',
    caseSensitive: false,
  );
  static final _continuation = RegExp(
    r'^(?:请\s*)?(?:继续(?:写|创作|上文|这篇|这个故事|正文|[。！!\s]|$)|续写|接着写|接上文|'
    r'(?:please\s+)?(?:continue\b|keep writing\b|write the next (?:part|chapter)\b))',
    caseSensitive: false,
  );

  static bool canSave(ChatMessage message) =>
      !message.isStreaming && message.content.trim().isNotEmpty;

  /// The immediately preceding prompt has to ask for a continuation.
  static String? continuationSource(List<ChatMessage> messages, int index) {
    if (index < 2 ||
        index >= messages.length ||
        messages[index].role != 'assistant') {
      return null;
    }
    final prompt = messages[index - 1];
    final previous = messages[index - 2];
    final owner = messages[index].conversationId;
    if (prompt.role != 'user' ||
        previous.role != 'assistant' ||
        prompt.conversationId != owner ||
        previous.conversationId != owner ||
        !_continuation.hasMatch(prompt.content.trim())) {
      return null;
    }
    return previous.groupId ?? previous.id;
  }

  Future<void> save(
    ChatMessage message, {
    required String fallbackTitle,
    String? continuationOf,
  }) async {
    final content = message.content.trim();
    if (!canSave(message)) return;
    final newline = content.indexOf('\n');
    final firstLine = newline < 0 ? content : content.substring(0, newline);
    final heading = _title.firstMatch(firstLine.trim());
    final title = heading == null
        ? null
        : [
            for (var i = 1; i <= heading.groupCount; i++)
              if (heading[i] case final value?) value.trim(),
          ].first;
    final excerpt = firstLine
        .split(RegExp(r'[。！？.!?：:;；]'))
        .first
        .replaceAll(RegExp(r'^[\s>*#-]+'), '')
        .trim();
    final inferred = String.fromCharCodes(excerpt.runes.take(36));
    final id = message.groupId ?? message.id;
    await _store.transaction(
      () => _store.upsert(_kind, id, {
        'title': title ?? (inferred.isEmpty ? fallbackTitle : inferred),
        'explicitTitle': title,
        'content': content,
        if (continuationOf != null && continuationOf != id)
          'continuationOf': continuationOf,
      }, ownerId: message.conversationId),
    );
  }

  Stream<List<SavedArticle>> watch() => _store.watchKind(_kind).map((rows) {
    final entries = {
      for (final row in rows)
        if (row.payload['title'] is String && row.payload['content'] is String)
          row.id: row,
    };

    ExtensionEntity root(ExtensionEntity entry) {
      final initial = entry;
      final visited = <String>{entry.id};
      var parent = entries[entry.payload['continuationOf']];
      while (parent != null) {
        if (parent.ownerId != entry.ownerId) break;
        if (!visited.add(parent.id)) return initial;
        entry = parent;
        parent = entries[entry.payload['continuationOf']];
      }
      return entry;
    }

    final grouped = <String, List<ExtensionEntity>>{};
    for (final entry in entries.values) {
      (grouped[root(entry).id] ??= []).add(entry);
    }
    return [
      for (final group in grouped.entries.toList().reversed)
        _compose(entries[group.key]!, group.value),
    ];
  });

  static SavedArticle _compose(
    ExtensionEntity root,
    List<ExtensionEntity> rows,
  ) {
    final title = root.payload['title'] as String;
    final ordered = <ExtensionEntity>[root];
    final visited = <String>{root.id};
    for (var i = 0; i < ordered.length; i++) {
      for (final row in rows) {
        if (row.payload['continuationOf'] == ordered[i].id &&
            visited.add(row.id)) {
          ordered.add(row);
        }
      }
    }
    return SavedArticle(
      id: root.id,
      title: title,
      markdown: [
        for (final row in ordered)
          if (row.payload['content'] case final String content)
            if (row.payload['explicitTitle'] == title)
              content.split('\n').skip(1).join('\n').trimLeft()
            else
              content,
      ].where((block) => block.isNotEmpty).join('\n\n'),
    );
  }
}
