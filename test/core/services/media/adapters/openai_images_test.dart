import 'dart:convert';
import 'dart:io';

import 'package:ryan/core/app_brand.dart';
import 'package:ryan/core/models/media_creation.dart';
import 'package:ryan/core/models/provider_oauth.dart';
import 'package:ryan/core/providers/settings_provider.dart';
import 'package:ryan/core/services/media/adapters/openai_images.dart';
import 'package:ryan/core/services/media/media_adapter.dart';
import 'package:ryan/core/services/media/media_request.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _model = 'gpt-image-2';
const _adapter = OpenAiImagesAdapter();
const _image = MediaRequest(
  modelId: _model,
  mode: MediaMode.image,
  prompt: 'A watercolor tree',
  aspectRatio: '3:2',
);

MediaContext _context(
  String baseUrl,
  http.Client client, {
  OAuthProvider? oauth,
}) => MediaContext(
  provider: ProviderConfig(
    id: 'provider',
    name: 'Test Images',
    baseUrl: baseUrl,
    apiKey: 'fixture',
    enabled: true,
    models: const [_model],
    oauthProvider: oauth,
    promptCacheKeyEnabled: true,
  ),
  client: client,
  apiKey: 'fixture',
  cancelToken: CancelToken(),
  requestId: 'media-turn-fixture',
);

void main() {
  test('GPT Image 2 sends supported 2K and 4K pixel sizes', () async {
    final sizes = <Object?>[];
    final client = MockClient((request) async {
      sizes.add((jsonDecode(request.body) as Map)['size']);
      return http.Response('{"data":[{"b64_json":"cGl4ZWxz"}]}', 200);
    });
    final context = _context('https://images.example.test/v1', client);
    for (final id in [
      _model,
      'gpt-image-2.6-flare',
      'gpt-image-2-2026-04-21',
    ]) {
      expect(_adapter.capabilities(context.provider, id).resolutions, [
        '1K',
        '2K',
        '4K',
      ]);
    }
    for (final id in ['gpt-image-1.5', 'dall-e-3', 'other-image-model']) {
      expect(_adapter.capabilities(context.provider, id).resolutions, isEmpty);
    }
    for (final (tier, ratio) in [
      ('2K', '1:1'),
      ('2K', '3:4'),
      ('4K', 'auto'),
      ('4K', '9:16'),
      ('4K', '21:9'),
    ]) {
      await _adapter
          .generate(
            context,
            MediaRequest(
              modelId: _model,
              mode: MediaMode.image,
              prompt: 'A tree',
              aspectRatio: ratio,
              resolution: tier,
            ),
          )
          .drain<void>();
    }
    expect(sizes, [
      '2048x2048',
      '1536x2048',
      '3840x2160',
      '2160x3840',
      '3840x1648',
    ]);
    await expectLater(
      _adapter.generate(
        context,
        const MediaRequest(
          modelId: _model,
          mode: MediaMode.image,
          prompt: 'A tree',
          aspectRatio: '1:1',
          resolution: '4K',
        ),
      ),
      emitsError(
        isA<MediaFailure>().having(
          (error) => error.kind,
          'kind',
          MediaFailureKind.parameters,
        ),
      ),
    );
  });

  test('Ryan image models send their own sizes and quality values', () async {
    final bodies = <Map<String, dynamic>>[];
    final client = MockClient((request) async {
      bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('{"data":[{"b64_json":"cGl4ZWxz"}]}', 200);
    });
    final context = _context('https://images.example.test/v1', client);
    final dalle = _adapter.capabilities(context.provider, 'dall-e-3');
    expect(dalle.aspectRatios, contains('7:4'));
    expect(dalle.qualities, ['standard', 'hd']);
    await _adapter
        .generate(
          context,
          const MediaRequest(
            modelId: 'dall-e-3',
            mode: MediaMode.image,
            prompt: 'A tree',
            aspectRatio: '7:4',
            parameters: {'quality': 'hd'},
          ),
        )
        .drain<void>();
    await _adapter
        .generate(
          context,
          const MediaRequest(
            modelId: 'my-image-model',
            mode: MediaMode.image,
            prompt: 'A tree',
            aspectRatio: '16:9',
            parameters: {'size': '1920x1080'},
          ),
        )
        .drain<void>();
    await _adapter
        .generate(
          context,
          const MediaRequest(
            modelId: 'my-image-model',
            mode: MediaMode.image,
            prompt: 'A tree',
            aspectRatio: '16:9',
          ),
        )
        .drain<void>();
    expect(bodies.map((body) => body['size']), [
      '1792x1024',
      '1920x1080',
      '1376x768',
    ]);
    expect(bodies.first['quality'], 'hd');
    expect(bodies.last.containsKey('quality'), isFalse);
  }, skip: !AppBrand.isVio);

  test('official image stream emits partial and completed images', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/images/generations');
      expect(request.headers['authorization'], 'Bearer fixture');
      final body = jsonDecode(request.body) as Map;
      expect(body['size'], '1536x1024');
      expect(body['stream'], true);
      expect(body['partial_images'], 2);
      expect(body.containsKey('prompt_cache_key'), isFalse);
      return http.Response(
        'data: {"type":"image_generation.partial_image","b64_json":"cHJldmlldw=="}\n\n'
        'data: {"type":"image_generation.completed","b64_json":"ZmluYWw="}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });
    final events = await _adapter
        .generate(_context('https://api.openai.com/v1', client), _image)
        .toList();
    expect(events, hasLength(2));
    expect((events.first as MediaPreview).base64, 'cHJldmlldw==');
    expect((events.last as MediaOutput).results.single.base64, 'ZmluYWw=');
  });

  test('stream moderation and incomplete streams produce typed errors', () async {
    for (final (data, kind) in [
      (
        'data: {"type":"error","error":{"code":"content_policy_violation"}}\n\n',
        MediaFailureKind.rejected,
      ),
      ('data: [DONE]\n\n', MediaFailureKind.invalidResponse),
    ]) {
      final client = MockClient(
        (_) async => http.Response(
          data,
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
      );
      await expectLater(
        _adapter
            .generate(_context('https://api.openai.com/v1', client), _image)
            .toList(),
        throwsA(
          isA<MediaFailure>().having((failure) => failure.kind, 'kind', kind),
        ),
      );
    }
  });

  test('Codex edits use a JSON data URI and an image turn ID', () async {
    final directory = await Directory.systemTemp.createTemp('codex-image-test');
    addTearDown(() => directory.delete(recursive: true));
    final reference = await File(
      '${directory.path}/reference.png',
    ).writeAsString('pixels');
    final client = MockClient((request) async {
      expect(
        request.url.toString(),
        '${OAuthProvider.chatgpt.baseUrl}/images/edits',
      );
      expect(request.headers['x-codex-image-turn-id'], 'media-turn-fixture');
      final body = jsonDecode(request.body) as Map;
      expect(body['model'], _model);
      expect(body['images'], [
        {'image_url': 'data:image/png;base64,cGl4ZWxz'},
      ]);
      expect(body.containsKey('n'), isFalse);
      expect(body.containsKey('stream'), isFalse);
      return http.Response('{"data":[{"b64_json":"ZmluYWw="}]}', 200);
    });
    final events = await _adapter
        .generate(
          _context(
            OAuthProvider.chatgpt.baseUrl,
            client,
            oauth: OAuthProvider.chatgpt,
          ),
          _image.copyWith(references: [MediaReference(reference.path)]),
        )
        .toList();
    expect((events.single as MediaOutput).results.single.base64, 'ZmluYWw=');
  });

  test(
    'compatible edits send a multipart image and accept a result URL',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'compatible-image-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final reference = await File(
        '${directory.path}/reference.png',
      ).writeAsString('pixels');
      final client = MockClient.streaming((request, body) async {
        expect(request.url.path, '/v1/images/edits');
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data; boundary='),
        );
        final fields = await utf8.decoder.bind(body).join();
        expect(fields, contains('name="image[]"; filename="reference.png"'));
        expect(fields, contains('name="prompt"'));
        expect(fields, contains(_image.prompt));
        return http.StreamedResponse(
          Stream.value(
            utf8.encode('{"data":[{"url":"https://result.test/image.png"}]}'),
          ),
          200,
        );
      });
      final events = await _adapter
          .generate(
            _context('https://gateway.test/v1', client),
            _image.copyWith(references: [MediaReference(reference.path)]),
          )
          .toList();
      expect(
        (events.single as MediaOutput).results.single.url?.host,
        'result.test',
      );
    },
  );
}
