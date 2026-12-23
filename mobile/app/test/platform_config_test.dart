import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Native config of the deep links and the store identity (ExecPlan
/// `ws7-store-readiness.md`, W1). The files are read as text: the test
/// runs from `app/`.
///
/// The identity checks (bundle ids, application id, team, deployment
/// target) guard values that this lane must never change.
void main() {
  String read(String path) => File(path).readAsStringSync();

  group('Android manifest', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final activity = RegExp(
      r'<activity\s[^>]*android:name="\.MainActivity"[\s\S]*?</activity>',
    ).firstMatch(manifest)!.group(0)!;
    final filters = RegExp(
      r'<intent-filter\b[^>]*>[\s\S]*?</intent-filter>',
    ).allMatches(activity).map((m) => m.group(0)!).toList();

    bool isBrowsableView(String filter) =>
        filter.contains('android.intent.action.VIEW') &&
        filter.contains('android.intent.category.DEFAULT') &&
        filter.contains('android.intent.category.BROWSABLE');

    test('flutter deep linking is off: app_links owns every link', () {
      expect(
        activity,
        matches(
          RegExp(
            r'<meta-data\s+android:name="flutter_deeplinking_enabled"\s+'
            r'android:value="false"\s*/>',
          ),
        ),
      );
    });

    test('a verified https filter for api.360ghar.com/tours/', () {
      final https = filters
          .where((f) => f.contains('android:scheme="https"'))
          .toList();
      expect(https, hasLength(1));
      final filter = https.single;
      expect(filter, contains('android:autoVerify="true"'));
      expect(isBrowsableView(filter), isTrue);
      expect(filter, contains('android:host="api.360ghar.com"'));
      expect(filter, contains('android:pathPrefix="/tours/"'));
    });

    test('a tours360 custom-scheme filter', () {
      final custom = filters
          .where((f) => f.contains('android:scheme="tours360"'))
          .toList();
      expect(custom, hasLength(1));
      expect(isBrowsableView(custom.single), isTrue);
      expect(custom.single, isNot(contains('android:autoVerify')));
    });

    test('no other host, path or scheme', () {
      final hosts = RegExp(
        r'android:host="([^"]*)"',
      ).allMatches(manifest).map((m) => m.group(1)).toList();
      expect(hosts, ['api.360ghar.com']);
      final prefixes = RegExp(
        r'android:pathPrefix="([^"]*)"',
      ).allMatches(manifest).map((m) => m.group(1)).toList();
      expect(prefixes, ['/tours/']);
      expect(manifest, isNot(contains('android:path=')));
      expect(manifest, isNot(contains('android:pathPattern=')));
      final schemes = RegExp(
        r'android:scheme="([^"]*)"',
      ).allMatches(manifest).map((m) => m.group(1)).toSet();
      expect(schemes, {'https', 'tours360'});
    });

    test('release networking does not depend on a sign-in plugin', () {
      expect(manifest, contains('android.permission.INTERNET'));
      expect(manifest, contains('android:hardwareAccelerated="true"'));
    });

    test('the launcher filter stays', () {
      expect(
        filters.where(
          (f) =>
              f.contains('android.intent.action.MAIN') &&
              f.contains('android.intent.category.LAUNCHER'),
        ),
        hasLength(1),
      );
    });
  });

  group('iOS', () {
    final plist = read('ios/Runner/Info.plist');

    test('FlutterDeepLinkingEnabled is false', () {
      expect(
        plist,
        matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')),
      );
    });

    test('the URL schemes keep tours360 and the Google placeholder', () {
      final schemes = RegExp(
        r'<key>CFBundleURLSchemes</key>\s*<array>([\s\S]*?)</array>',
      ).firstMatch(plist)!.group(1)!;
      final values = RegExp(
        r'<string>([^<]*)</string>',
      ).allMatches(schemes).map((m) => m.group(1)).toList();
      expect(values, [
        'com.googleusercontent.apps.REPLACE-WITH-IOS-CLIENT-ID',
        'tours360',
      ]);
    });

    test('the associated domain is applinks:api.360ghar.com only', () {
      final entitlements = read('ios/Runner/Runner.entitlements');
      final domains = RegExp(
        r'<key>com\.apple\.developer\.associated-domains</key>\s*'
        r'<array>([\s\S]*?)</array>',
      ).firstMatch(entitlements)!.group(1)!;
      final values = RegExp(
        r'<string>([^<]*)</string>',
      ).allMatches(domains).map((m) => m.group(1)).toList();
      expect(values, ['applinks:api.360ghar.com']);
    });
  });

  group('identity (never changed by this lane)', () {
    final pbxproj = read('ios/Runner.xcodeproj/project.pbxproj');

    List<String> settingValues(String key) => RegExp(
      '\\b$key = ([^;]+);',
    ).allMatches(pbxproj).map((m) => m.group(1)!.trim()).toList();

    test('bundle ids: 3 Runner and 3 RunnerTests configurations', () {
      final ids = settingValues('PRODUCT_BUNDLE_IDENTIFIER');
      expect(ids, hasLength(6));
      expect(ids.where((v) => v == 'app.agentpilot.tours360'), hasLength(3));
      expect(
        ids.where((v) => v == 'app.agentpilot.tours360.RunnerTests'),
        hasLength(3),
      );
    });

    test('deployment target 15.0 in all 3 project configurations', () {
      final targets = settingValues('IPHONEOS_DEPLOYMENT_TARGET');
      expect(targets, ['15.0', '15.0', '15.0']);
      expect(read('ios/Podfile'), contains("platform :ios, '15.0'"));
      expect(
        read('packages/pano_capture/ios/pano_capture.podspec'),
        contains("s.platform         = :ios, '15.0'"),
      );
    });

    test('development team HMWGCVU4SV in all 3 Runner configurations', () {
      expect(settingValues('DEVELOPMENT_TEAM'), [
        'HMWGCVU4SV',
        'HMWGCVU4SV',
        'HMWGCVU4SV',
      ]);
    });

    test('Android application id and namespace', () {
      final gradle = read('android/app/build.gradle.kts');
      final ids = RegExp(
        r'applicationId = "([^"]*)"',
      ).allMatches(gradle).map((m) => m.group(1)).toList();
      expect(ids, ['app.agentpilot.tours360']);
      expect(gradle, contains('namespace = "app.agentpilot.tours360"'));
    });
  });
}
