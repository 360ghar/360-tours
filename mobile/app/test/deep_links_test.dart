import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/deep_links.dart';
import 'package:tours360/core/env.dart';

import 'support/seeded.dart';

void main() {
  group('parseDeepLink', () {
    test('v/{code} opens the asset detail (share link)', () {
      final intent =
          parseDeepLink(Uri.parse('tours360://v/abc12'))! as OpenAssetIntent;
      expect(intent.ref, 'abc12');
      expect(intent.toViewer, isFalse);
    });

    test('view/{tourId} opens the pano viewer', () {
      final intent =
          parseDeepLink(Uri.parse('tours360://view/tour-1'))!
              as OpenAssetIntent;
      expect(intent.ref, 'tour-1');
      expect(intent.toViewer, isTrue);
    });

    test('legacy view3d/{tourId} falls back to the pano viewer', () {
      final intent =
          parseDeepLink(Uri.parse('tours360://view3d/tour-1'))!
              as OpenAssetIntent;
      expect(intent.ref, 'tour-1');
      expect(intent.toViewer, isTrue);
    });

    test('https share links parse the same way', () {
      final intent =
          parseDeepLink(Uri.parse('https://api.360ghar.com/v/zz9'))!
              as OpenAssetIntent;
      expect(intent.ref, 'zz9');
      expect(intent.toViewer, isFalse);
    });

    test('trailing slashes are tolerated', () {
      final intent =
          parseDeepLink(Uri.parse('tours360://view/tour-1/'))!
              as OpenAssetIntent;
      expect(intent.ref, 'tour-1');
    });

    test('unknown paths are ignored', () {
      expect(parseDeepLink(Uri.parse('tours360://embed/tour-1')), isNull);
      expect(parseDeepLink(Uri.parse('tours360://settings')), isNull);
      expect(parseDeepLink(Uri.parse('tours360://')), isNull);
      expect(parseDeepLink(Uri.parse('https://example.com/other/x')), isNull);
    });
  });

  group('deepLinkBrowserUrl', () {
    test('http(s) URIs pass through unchanged', () {
      final uri = Uri.parse('https://api.360ghar.com/v/abc');
      expect(deepLinkBrowserUrl(uri), uri);
    });

    test('custom-scheme viewer link is rebuilt from segments', () {
      expect(
        deepLinkBrowserUrl(Uri.parse('tours360://view/tour-1')),
        Uri.parse('${Env.viewerBase}/view/tour-1'),
      );
    });

    test('custom-scheme legacy 3d link falls back to the pano viewer URL', () {
      expect(
        deepLinkBrowserUrl(Uri.parse('tours360://view3d/tour-1')),
        Uri.parse('${Env.viewerBase}/view/tour-1'),
      );
    });

    test('custom-scheme share link uses the API root', () {
      expect(
        deepLinkBrowserUrl(Uri.parse('tours360://v/abc12')),
        Uri.parse('${Env.apiRoot}/v/abc12'),
      );
    });
  });

  group('parseDeepLink: tours prefix and create links (ws7 W1)', () {
    DeepLinkIntent? parse(String link) => parseDeepLink(Uri.parse(link));

    test('https create link with a property id', () {
      expect(
        parse('https://api.360ghar.com/tours/create/42'),
        const CreateTourIntent(propertyId: 42),
      );
    });

    test('custom-scheme create link with a property id', () {
      expect(
        parse('tours360://create/42'),
        const CreateTourIntent(propertyId: 42),
      );
    });

    test('"new", no id, or a bad id opens the flow with no property', () {
      for (final link in [
        'https://api.360ghar.com/tours/create/new',
        'https://api.360ghar.com/tours/create',
        'https://api.360ghar.com/tours/create/',
        'tours360://create/new',
        'tours360://create',
        'https://api.360ghar.com/tours/create/abc',
        'https://api.360ghar.com/tours/create/-3',
        'https://api.360ghar.com/tours/create/0',
        'https://api.360ghar.com/tours/create/+5',
        'https://api.360ghar.com/tours/create/0x10',
        'https://api.360ghar.com/tours/create/1.5',
        'https://api.360ghar.com/tours/create/99999999999999999999',
      ]) {
        expect(parse(link), const CreateTourIntent(), reason: link);
      }
    });

    test('one leading tours segment is dropped for share and viewer links', () {
      expect(
        parse('https://api.360ghar.com/tours/v/abc'),
        const OpenAssetIntent(ref: 'abc', toViewer: false),
      );
      expect(
        parse('https://api.360ghar.com/tours/view/12'),
        const OpenAssetIntent(ref: '12', toViewer: true),
      );
      expect(
        parse('https://api.360ghar.com/tours/view3d/12'),
        const OpenAssetIntent(ref: '12', toViewer: true),
      );
    });

    test('only one tours segment is dropped, and only for http(s)', () {
      expect(parse('https://api.360ghar.com/tours'), isNull);
      expect(parse('https://api.360ghar.com/tours/'), isNull);
      expect(parse('https://api.360ghar.com/tours/tours/create/5'), isNull);
      expect(parse('https://api.360ghar.com/tours/view'), isNull);
      expect(parse('https://api.360ghar.com/tours/other/x'), isNull);
    });

    test('intents have value equality', () {
      expect(
        const CreateTourIntent(propertyId: 7),
        CreateTourIntent(propertyId: int.parse('7')),
      );
      expect(
        const CreateTourIntent(propertyId: 7).hashCode,
        CreateTourIntent(propertyId: int.parse('7')).hashCode,
      );
      expect(
        const CreateTourIntent(propertyId: 7),
        isNot(const CreateTourIntent()),
      );
      expect(
        OpenAssetIntent(ref: 'a${1}', toViewer: true),
        const OpenAssetIntent(ref: 'a1', toViewer: true),
      );
      expect(
        const OpenAssetIntent(ref: 'a1', toViewer: true),
        isNot(const OpenAssetIntent(ref: 'a1', toViewer: false)),
      );
    });
  });

  group('deepLinkLocation', () {
    test('a property id becomes the propertyId query parameter', () {
      expect(
        deepLinkLocation(const CreateTourIntent(propertyId: 42)),
        '/capture?propertyId=42',
      );
    });

    test('no property opens /capture', () {
      expect(deepLinkLocation(const CreateTourIntent()), '/capture');
    });
  });

  group('deepLinkBrowserUrl: tours links are rebuilt (no app-link loop)', () {
    Uri browser(String link) => deepLinkBrowserUrl(Uri.parse(link));

    test('viewer links go to the web viewer', () {
      expect(
        browser('https://api.360ghar.com/tours/view/12'),
        Uri.parse('${Env.viewerBase}/view/12'),
      );
      expect(
        browser('https://api.360ghar.com/tours/view3d/12'),
        Uri.parse('${Env.viewerBase}/view/12'),
      );
    });

    test('share links go to the API root share URL', () {
      expect(
        browser('https://api.360ghar.com/tours/v/abc'),
        Uri.parse('${Env.apiRoot}/v/abc'),
      );
    });

    test('other tours links go to the viewer home', () {
      for (final link in [
        'https://api.360ghar.com/tours/create/5',
        'https://api.360ghar.com/tours',
        'https://api.360ghar.com/tours/view',
        'https://api.360ghar.com/tours/v',
        'https://api.360ghar.com/tours/x/y',
      ]) {
        expect(browser(link), Uri.parse(Env.viewerBase), reason: link);
      }
    });

    test('no tours input comes back under https://api.360ghar.com/tours/', () {
      // Android opens that prefix in this app (verified app link), so a
      // browser URL under it would launch the app again.
      const inputs = [
        'https://api.360ghar.com/tours/view/12',
        'https://api.360ghar.com/tours/view/12/',
        'https://api.360ghar.com/tours/view3d/12',
        'https://api.360ghar.com/tours/v/abc',
        'https://api.360ghar.com/tours/create/5',
        'https://api.360ghar.com/tours/create/new',
        'https://api.360ghar.com/tours/create',
        'https://api.360ghar.com/tours',
        'https://api.360ghar.com/tours/',
        'https://api.360ghar.com/tours/view',
        'https://api.360ghar.com/tours/v',
        'https://api.360ghar.com/tours/x/y',
        'https://api.360ghar.com/tours/tours/view/12',
        'http://api.360ghar.com/tours/view/12',
      ];
      for (final link in inputs) {
        final url = browser(link).toString();
        expect(
          url.startsWith('https://api.360ghar.com/tours/'),
          isFalse,
          reason: '$link -> $url',
        );
        expect(url.startsWith('http://api.360ghar.com/tours/'), isFalse);
      }
    });
  });

  test('no link throws, and an app link never leaves our two hosts', () {
    forSeeds(4000, (random) {
      final part = [
        'v', 'view', 'view3d', 'create', 'tours', 'new', '12', 'abc', '',
        '%2F', '%3Fx=1', '%23', '%FF', '%zz', '..', 'evil.example', '@evil',
      ];
      final uri = Uri.tryParse(
        '${random.pick(['tours360://', 'https://tours.360ghar.com/', 'tours360:///'])}'
        '${[for (var i = random.nextInt(4); i >= 0; i--) random.pick(part)].join('/')}',
      );
      if (uri == null) return;
      final intent = parseDeepLink(uri);
      if (intent is! OpenAssetIntent) return;
      final url = deepLinkBrowserUrl(uri);
      expect(url.scheme, 'https', reason: '$uri');
      expect(
        [Uri.parse(Env.viewerBase).host, Uri.parse(Env.apiRoot).host],
        contains(url.host),
        reason: '$uri',
      );
    });
  });
}
