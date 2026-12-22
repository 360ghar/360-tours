import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/l10n/app_localizations.dart';

Map<String, dynamic> _arb(String name) =>
    jsonDecode(File('lib/l10n/$name').readAsStringSync())
        as Map<String, dynamic>;

/// Message keys (no `@@locale`, no `@key` metadata).
Iterable<String> _keys(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@'));

/// Placeholder names used in an ICU message: `{name}` and `{count, plural…}`.
Set<String> _placeholders(String message) =>
    RegExp(r'\{\s*([A-Za-z_]\w*)\s*[,}]')
        .allMatches(message)
        .map((m) => m.group(1)!)
        .toSet();

void main() {
  final en = _arb('app_en.arb');
  final hi = _arb('app_hi.arb');

  test('the ARB files declare their locales', () {
    expect(en['@@locale'], 'en');
    expect(hi['@@locale'], 'hi');
  });

  test('app_hi.arb has exactly the keys of app_en.arb', () {
    expect(_keys(hi).toSet(), _keys(en).toSet());
  });

  test('each Hindi message uses the placeholders of its English message', () {
    for (final key in _keys(en)) {
      expect(
        _placeholders(hi[key] as String),
        _placeholders(en[key] as String),
        reason: key,
      );
    }
  });

  test('each English placeholder is declared in the metadata', () {
    for (final key in _keys(en)) {
      final used = _placeholders(en[key] as String);
      final meta = en['@$key'] as Map<String, dynamic>?;
      final declared =
          (meta?['placeholders'] as Map<String, dynamic>?)?.keys.toSet() ??
          <String>{};
      expect(declared, used, reason: key);
    }
  });

  test('each Hindi message contains Devanagari text', () {
    final devanagari = RegExp(r'[ऀ-ॿ]');
    for (final key in _keys(hi)) {
      expect(devanagari.hasMatch(hi[key] as String), isTrue, reason: key);
    }
  });

  test('keys start with their feature', () {
    const prefixes = [
      'capture',
      'guided',
      'intake',
      'cloud',
      'mode',
      'settings',
      'account',
      'permission',
    ];
    for (final key in _keys(en)) {
      expect(prefixes.any(key.startsWith), isTrue, reason: key);
    }
  });

  test('the generated class supports English and Hindi', () {
    expect(
      AppLocalizations.supportedLocales.map((l) => l.languageCode),
      containsAll(['en', 'hi']),
    );
    expect(
      lookupAppLocalizations(const Locale('en')).settingsTitle,
      'Settings',
    );
    expect(
      lookupAppLocalizations(const Locale('hi')).settingsTitle,
      'सेटिंग्स',
    );
  });

  test('the generated Dart matches the ARB text', () {
    // A stale generated file (ARB edited, gen-l10n not run) fails here.
    final enL = lookupAppLocalizations(const Locale('en'));
    final hiL = lookupAppLocalizations(const Locale('hi'));
    expect(
      enL.captureReviewPropertyNotInList,
      en['captureReviewPropertyNotInList'],
    );
    expect(
      hiL.captureReviewPropertyNotInList,
      hi['captureReviewPropertyNotInList'],
    );
    expect(enL.captureReviewShotsCaptured(3), '3 shots captured');
    expect(enL.captureReviewShotsCaptured(1), '1 shot captured');
    expect(hiL.captureReviewShotsCaptured(3), '3 फ़ोटो ली गईं');
  });
}
