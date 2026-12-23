import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Permission texts (ExecPlan `ws7-store-readiness.md`, W2): every iOS usage
/// key has an English text in `Info.plist` and a Hindi text in
/// `hi.lproj/InfoPlist.strings`, the Xcode project ships the Hindi file,
/// and the Android rationale strings equal the ARB texts in both languages.
/// The files are read as text: the test runs from `app/`.
void main() {
  String read(String path) => File(path).readAsStringSync();
  final devanagari = RegExp(r'[ऀ-ॿ]');

  group('iOS', () {
    final plist = read('ios/Runner/Info.plist');
    final english = {
      for (final m in RegExp(
        r'<key>(NS\w+UsageDescription)</key>\s*<string>([^<]*)</string>',
      ).allMatches(plist))
        m.group(1)!: m.group(2)!,
    };
    final hindi = {
      for (final m in RegExp(
        r'^"(\w+)"\s*=\s*"((?:[^"\\]|\\.)*)";',
        multiLine: true,
      ).allMatches(read('ios/Runner/hi.lproj/InfoPlist.strings')))
        m.group(1)!: m.group(2)!,
    };

    test('Info.plist has the six usage keys with English text', () {
      expect(english.keys.toSet(), {
        'NSCameraUsageDescription',
        'NSMotionUsageDescription',
        'NSPhotoLibraryUsageDescription',
        'NSPhotoLibraryAddUsageDescription',
        'NSLocationWhenInUseUsageDescription',
        'NSLocalNetworkUsageDescription',
      });
      for (final e in english.entries) {
        expect(e.value.trim(), isNotEmpty, reason: e.key);
        expect(devanagari.hasMatch(e.value), isFalse, reason: e.key);
      }
    });

    test('every usage key has a Hindi text in Devanagari', () {
      expect(hindi.keys.toSet(), english.keys.toSet());
      for (final e in hindi.entries) {
        expect(devanagari.hasMatch(e.value), isTrue, reason: e.key);
      }
    });

    test('CFBundleLocalizations lists en and hi', () {
      final list = RegExp(
        r'<key>CFBundleLocalizations</key>\s*<array>([\s\S]*?)</array>',
      ).firstMatch(plist)!.group(1)!;
      final values = RegExp(r'<string>([^<]*)</string>')
          .allMatches(list)
          .map((m) => m.group(1))
          .toList();
      expect(values, ['en', 'hi']);
    });

    test('the Xcode project ships hi.lproj/InfoPlist.strings', () {
      final pbx = read('ios/Runner.xcodeproj/project.pbxproj');
      final regions = RegExp(r'knownRegions = \(([^)]*)\);')
          .firstMatch(pbx)!
          .group(1)!;
      expect(
        regions.split(',').map((r) => r.trim()).where((r) => r.isNotEmpty),
        containsAll(['en', 'Base', 'hi']),
      );
      final group = RegExp(
        r'(\w{24}) /\* InfoPlist\.strings \*/ = \{\s*isa = PBXVariantGroup;'
        r'\s*children = \(\s*(\w{24}) /\* hi \*/,\s*\);'
        r'\s*name = InfoPlist\.strings;',
      ).firstMatch(pbx);
      expect(group, isNotNull);
      final groupId = group!.group(1)!;
      final fileId = group.group(2)!;
      expect(
        pbx,
        contains(
          '$fileId /* hi */ = {isa = PBXFileReference; '
          'lastKnownFileType = text.plist.strings; name = hi; '
          'path = hi.lproj/InfoPlist.strings;',
        ),
      );
      // The Runner target's Resources phase copies it.
      final buildFile = RegExp(
        '(\\w{24}) /\\* InfoPlist\\.strings in Resources \\*/ = '
        '\\{isa = PBXBuildFile; fileRef = $groupId ',
      ).firstMatch(pbx)!.group(1)!;
      final runnerResources = RegExp(
        r'97C146EC1CF9000F007C117D /\* Resources \*/ = \{[\s\S]*?\};',
      ).firstMatch(pbx)!.group(0)!;
      expect(runnerResources, contains(buildFile));
    });
  });

  group('Android', () {
    /// `<string>` values with the Android escapes undone.
    Map<String, String> strings(String path) => {
      for (final m in RegExp(
        r'<string name="(\w+)">([\s\S]*?)</string>',
      ).allMatches(read(path)))
        m.group(1)!: m
            .group(2)!
            .replaceAll(r"\'", "'")
            .replaceAll(r'\"', '"')
            .replaceAll(r'\n', '\n')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&amp;', '&'),
    };
    Map<String, dynamic> arb(String lang) =>
        jsonDecode(read('lib/l10n/app_$lang.arb')) as Map<String, dynamic>;

    const arbKeyOf = {
      'permission_camera_rationale': 'permissionCameraRationale',
      'permission_photos_rationale': 'permissionPhotosRationale',
      'permission_location_rationale': 'permissionLocationRationale',
    };
    final en = strings('android/app/src/main/res/values/strings.xml');
    final hi = strings('android/app/src/main/res/values-hi/strings.xml');

    test('values and values-hi have the same rationale names', () {
      expect(en.keys.toSet(), arbKeyOf.keys.toSet());
      expect(hi.keys.toSet(), en.keys.toSet());
    });

    test('each rationale equals its ARB text, per language', () {
      for (final (lang, xml) in [('en', en), ('hi', hi)]) {
        final texts = arb(lang);
        for (final e in arbKeyOf.entries) {
          expect(xml[e.key], texts[e.value], reason: '$lang ${e.key}');
        }
      }
      for (final text in hi.values) {
        expect(devanagari.hasMatch(text), isTrue, reason: text);
      }
    });

    test('network and foreground location only, with optional GPS', () {
      final xml = read('android/app/src/main/AndroidManifest.xml');
      final uses = RegExp(r'<uses-permission[^>]*android:name="([^"]+)"')
          .allMatches(xml)
          .map((m) => m[1]);
      expect(
        uses,
        unorderedEquals([
          'android.permission.INTERNET',
          'android.permission.ACCESS_FINE_LOCATION',
          'android.permission.ACCESS_COARSE_LOCATION',
        ]),
      );
      expect(
        xml,
        contains('android.hardware.location.gps" android:required="false"'),
      );
      final plugin = read(
        'packages/pano_capture/android/src/main/AndroidManifest.xml',
      );
      expect(plugin, contains('android.permission.CAMERA'));
      expect(
        plugin,
        contains('android.hardware.camera" android:required="false"'),
      );
    });
  });
}
