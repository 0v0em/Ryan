import 'package:ryan/utils/ryan_file_uri.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recognizes private iOS data paths across container changes', () {
    const id = 'A1B2C3D4-E5F6-7890-ABCD-EF1234567890';
    for (final root in [
      '/var/mobile/Containers/Data/Application/$id/Library/Application Support/kelivo-data',
      '/Users/alice/Library/Developer/CoreSimulator/Devices/$id/data/Containers/Data/Application/$id/Library/Application Support/kelivo-data',
    ]) {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '$root/upload/file.txt',
          allowGenericFallback: false,
        ),
        'kelivo-file:///upload/file.txt',
      );
    }
    expect(
      RyanFileUri.tryEncodeLegacyAbsolutePath(
        '/var/mobile/Containers/Data/Application/$id/Library/Application Support/unrelated/upload/file.txt',
        allowGenericFallback: false,
      ),
      isNull,
    );
  });

  group('RyanFileUri encode/decode roundtrip', () {
    test('handles spaces, #, %, and Unicode filenames', () {
      const cases = <String>[
        'hello world.png',
        'hash#tag.png',
        'percent%20done.png',
        '写真_😀.png',
        'nested/dir/file name (1).png',
      ];

      for (final name in cases) {
        final abs = '/data/app/upload/$name';
        final uri = RyanFileUri.encodeFromAbsolute(abs, root: '/data/app');
        expect(uri, isNotNull, reason: name);
        expect(RyanFileUri.isRyanFileUri(uri!), isTrue);

        final segments = RyanFileUri.decodeToSegments(uri);
        expect(segments, isNotNull, reason: name);
        expect(segments!.first, 'upload');
        expect(segments.skip(1).join('/'), name);

        final again = RyanFileUri.encodeFromAbsolute(
          RyanFileUri.resolveToAbsolute(uri, root: '/data/app')!,
          root: '/data/app',
        );
        expect(again, uri);
      }
    });
  });

  group('RyanFileUri.decodeToSegments rejects invalid URIs', () {
    test(
      'rejects path traversal, unknown managed root, host, query/fragment',
      () {
        const invalid = <String>[
          'kelivo-file:///../secret',
          'kelivo-file:///unknown/a.png',
          'kelivo-file://host/upload/a.png',
          'kelivo-file:///upload/a.png?x=1',
          'kelivo-file:///upload/a.png#frag',
          'kelivo-file:///upload//a.png',
          'kelivo-file:///upload/',
          'kelivo-file:///upload',
          'kelivo-file:///',
          'kelivo-file:',
          'file:///upload/a.png',
        ];

        for (final uri in invalid) {
          expect(RyanFileUri.decodeToSegments(uri), isNull, reason: uri);
        }
      },
    );

    test('rejects empty path segments and dot segments', () {
      expect(
        RyanFileUri.decodeToSegments('kelivo-file:///images/a//b.png'),
        isNull,
      );
      expect(
        RyanFileUri.decodeToSegments('kelivo-file:///images/./a.png'),
        isNull,
      );
      expect(
        RyanFileUri.decodeToSegments('kelivo-file:///images/foo/../a.png'),
        isNull,
      );
    });

    test('returns null for malformed percent encoding', () {
      for (final uri in const [
        'kelivo-file:///upload/%ZZ.pdf',
        'kelivo-file:///upload/%.pdf',
        'kelivo-file:///upload/%FF.pdf',
      ]) {
        expect(RyanFileUri.decodeToSegments(uri), isNull, reason: uri);
      }
    });
  });

  group('RyanFileUri.resolveToAbsolute', () {
    test('joins under POSIX root without existence checks', () {
      final abs = RyanFileUri.resolveToAbsolute(
        'kelivo-file:///upload/nested/a.png',
        root: '/var/mobile/Documents',
      );
      expect(abs, '/var/mobile/Documents/upload/nested/a.png');
    });

    test('joins under Windows-style root', () {
      final abs = RyanFileUri.resolveToAbsolute(
        'kelivo-file:///images/photo.png',
        root: r'C:\Users\me\AppData\Local\Ryan',
      );
      expect(abs, r'C:\Users\me\AppData\Local\Ryan\images\photo.png');
    });

    test('returns null for invalid URI', () {
      expect(
        RyanFileUri.resolveToAbsolute(
          'kelivo-file:///unknown/a.png',
          root: '/tmp/root',
        ),
        isNull,
      );
    });
  });

  group('RyanFileUri.tryEncodeLegacyAbsolutePath', () {
    test('encodes iOS Documents style paths even when file is missing', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/var/mobile/Containers/Data/Application/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/Documents/upload/x.png',
        ),
        'kelivo-file:///upload/x.png',
      );
    });

    test('encodes Windows AppData kelivo style paths case-insensitively', () {
      for (final folder in ['kelivo', 'Ryan', 'RYAN']) {
        expect(
          RyanFileUri.tryEncodeLegacyAbsolutePath(
            'C:/Users/me/AppData/Local/$folder/images/Pic.PNG',
            allowGenericFallback: false,
          ),
          'kelivo-file:///images/Pic.PNG',
          reason: folder,
        );
      }
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          'C:/Users/me/AppData/Roaming/kelivo/avatars/a.png',
          allowGenericFallback: false,
        ),
        'kelivo-file:///avatars/a.png',
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          r'C:\Users\old-user\AppData\Roaming\com.psyche\kelivo\upload\legacy.pdf',
          allowGenericFallback: false,
        ),
        'kelivo-file:///upload/legacy.pdf',
      );
      // Bare .../Ryan/images without AppData must not match.
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          'C:/Users/me/Projects/Ryan/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      // Suffix / prefix folder names must not match.
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          'C:/Users/me/AppData/Local/RyanNotes/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
    });

    test(
      'encodes Android package-private app_flutter and files style paths',
      () {
        expect(
          RyanFileUri.tryEncodeLegacyAbsolutePath(
            '/data/user/0/com.psyche.kelivo/app_flutter/fonts/a.ttf',
            allowGenericFallback: false,
          ),
          'kelivo-file:///fonts/a.ttf',
        );
        expect(
          RyanFileUri.tryEncodeLegacyAbsolutePath(
            '/data/user/0/com.psyche.kelivo/files/upload/doc.pdf',
            allowGenericFallback: false,
          ),
          'kelivo-file:///upload/doc.pdf',
        );
        // Non-kelivo package must not be claimed without generic fallback.
        expect(
          RyanFileUri.tryEncodeLegacyAbsolutePath(
            '/data/user/0/com.example/app_flutter/fonts/a.ttf',
            allowGenericFallback: false,
          ),
          isNull,
        );
      },
    );

    test('rejects lookalike bundles, fake UUIDs, and nested archives', () {
      // Ordinary paths / substring Ryan.
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/Users/alice/Documents/images/report.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/Users/alice/Projects/Ryan/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      // Similar-but-not-whitelist bundles/packages.
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/Users/alice/Library/Containers/com.other.kelivo.notes/Data/Documents/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/Users/alice/Library/Application Support/com.other.kelivo.notes/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/data/user/0/com.other.kelivo.notes/app_flutter/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          'C:/Users/me/AppData/Local/RyanNotes/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      // Fake / short UUID under real iOS root.
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/var/mobile/Containers/Data/Application/ABC/Documents/upload/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      // Nested archives: prefixing a valid sandbox path must not claim it.
      for (final nested in const [
        '/tmp/archive/var/mobile/Containers/Data/Application/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/Documents/images/x.png',
        '/tmp/archive/Users/alice/Library/Developer/CoreSimulator/Devices/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/data/Containers/Data/Application/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/Documents/images/sim.png',
        '/tmp/archive/Users/alice/Library/Application Support/com.psyche.kelivo/images/a.png',
        '/tmp/archive/Users/alice/Library/Containers/com.psyche.kelivo/Data/Documents/upload/x.png',
        '/tmp/archive/C:/Users/me/AppData/Local/Ryan/images/Pic.PNG',
        '/tmp/archive/data/user/0/com.psyche.kelivo/app_flutter/fonts/a.ttf',
      ]) {
        expect(
          RyanFileUri.tryEncodeLegacyAbsolutePath(
            nested,
            allowGenericFallback: false,
          ),
          isNull,
          reason: nested,
        );
      }
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/tmp/playground/app_flutter/images/x.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '//server/share/images/a.png',
          allowGenericFallback: false,
        ),
        isNull,
      );
    });

    test('encodes iOS Simulator CoreSimulator UUID Documents paths', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/Users/alice/Library/Developer/CoreSimulator/Devices/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/data/Containers/Data/Application/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/Documents/images/sim.png',
          allowGenericFallback: false,
        ),
        'kelivo-file:///images/sim.png',
      );
    });

    test('encodes iOS file: URI via portable slash path', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          'file:///var/mobile/Containers/Data/Application/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/Documents/images/pic.png',
          allowGenericFallback: false,
        ),
        'kelivo-file:///images/pic.png',
      );
    });

    test('normalizes Windows managed root Images casing under AppData', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          r'C:\Users\me\AppData\Local\Ryan\Images\x.png',
          allowGenericFallback: false,
        ),
        'kelivo-file:///images/x.png',
      );
    });

    test('encodes macOS Application Support kelivo bundle paths', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/Users/alice/Library/Application Support/com.psyche.kelivo/images/a.png',
          allowGenericFallback: false,
        ),
        'kelivo-file:///images/a.png',
      );
    });

    test('uses generic managed-subdir fallback', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/some/random/place/images/nested/file.png',
        ),
        'kelivo-file:///images/nested/file.png',
      );
    });

    test('rejects POSIX backslash filenames instead of splitting path', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          r'/var/mobile/Containers/Data/Application/A1B2C3D4-E5F6-7890-ABCD-EF1234567890/Documents/images/a\b.png',
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          r'/some/random/place/images/a\b.png',
        ),
        isNull,
      );
    });

    test('returns null when managed root/filename requirements fail', () {
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/var/mobile/Documents/cache/x.png',
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/var/mobile/Documents/upload',
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath(
          '/var/mobile/Documents/upload/',
        ),
        isNull,
      );
      expect(
        RyanFileUri.tryEncodeLegacyAbsolutePath('/tmp/only-file.png'),
        isNull,
      );
    });
  });

  group('RyanFileUri.isRyanFileUri', () {
    test('is a cheap prefix check', () {
      expect(
        RyanFileUri.isRyanFileUri('kelivo-file:///upload/a.png'),
        isTrue,
      );
      expect(RyanFileUri.isRyanFileUri('kelivo-file:anything'), isTrue);
      expect(RyanFileUri.isRyanFileUri('file:///upload/a.png'), isFalse);
      expect(
        RyanFileUri.isRyanFileUri('Ryan-file:///upload/a.png'),
        isFalse,
      );
      expect(RyanFileUri.isRyanFileUri(''), isFalse);
    });
  });

  group('RyanFileUri.encodeFromAbsolute', () {
    test('encodes only paths under root/<managed>/', () {
      expect(
        RyanFileUri.encodeFromAbsolute(
          '/data/app/upload/a.png',
          root: '/data/app',
        ),
        'kelivo-file:///upload/a.png',
      );
      expect(
        RyanFileUri.encodeFromAbsolute(
          '/data/app/images/nested/b.png',
          root: '/data/app',
        ),
        'kelivo-file:///images/nested/b.png',
      );
    });

    test('returns null for external or unmanaged paths', () {
      expect(
        RyanFileUri.encodeFromAbsolute(
          '/other/place/upload/a.png',
          root: '/data/app',
        ),
        isNull,
      );
      expect(
        RyanFileUri.encodeFromAbsolute(
          '/data/app/cache/a.png',
          root: '/data/app',
        ),
        isNull,
      );
      expect(
        RyanFileUri.encodeFromAbsolute('/data/app/upload', root: '/data/app'),
        isNull,
      );
    });

    test('encodes Windows-style absolute paths under root', () {
      expect(
        RyanFileUri.encodeFromAbsolute(
          r'C:\Users\me\AppData\Local\Ryan\upload\a.png',
          root: r'C:\Users\me\AppData\Local\Ryan',
        ),
        'kelivo-file:///upload/a.png',
      );
    });

    test('rejects backslash in filename segments', () {
      expect(
        RyanFileUri.encodeFromAbsolute(
          r'/data/app/upload/a\b.png',
          root: '/data/app',
        ),
        isNull,
      );
      expect(
        RyanFileUri.decodeToSegments('kelivo-file:///upload/a%5Cb.png'),
        isNull,
      );
    });
    test('percent-encodes special characters in filenames', () {
      expect(
        RyanFileUri.encodeFromAbsolute(
          '/data/app/upload/report final.pdf',
          root: '/data/app',
        ),
        'kelivo-file:///upload/report%20final.pdf',
      );
      expect(
        RyanFileUri.encodeFromAbsolute(
          '/data/app/upload/a#b.png',
          root: '/data/app',
        ),
        'kelivo-file:///upload/a%23b.png',
      );
    });
  });
}
