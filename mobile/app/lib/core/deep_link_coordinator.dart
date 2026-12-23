// What the app does with an incoming deep link (ExecPlan
// `ws7-store-readiness.md`, W1). Pure Dart: the caller injects the current
// user, the asset lookup and the navigation, so tests need no Supabase,
// `app_links` or router. `app_deep_links.dart` wires it to the app.

import 'campaign_touch.dart';
import 'deep_links.dart';
import 'models/models.dart';

/// A navigation that the coordinator asks the app to do.
sealed class DeepLinkAction {
  const DeepLinkAction();
}

/// Replace the route stack with [location] (`router.go`).
class DeepLinkGo extends DeepLinkAction {
  const DeepLinkGo(this.location);

  final String location;

  @override
  bool operator ==(Object other) =>
      other is DeepLinkGo && other.location == location;

  @override
  int get hashCode => Object.hash(DeepLinkGo, location);

  @override
  String toString() => 'DeepLinkGo($location)';
}

/// Push [location] on top of the current route (`router.push`).
class DeepLinkPush extends DeepLinkAction {
  const DeepLinkPush(this.location);

  final String location;

  @override
  bool operator ==(Object other) =>
      other is DeepLinkPush && other.location == location;

  @override
  int get hashCode => Object.hash(DeepLinkPush, location);

  @override
  String toString() => 'DeepLinkPush($location)';
}

/// Open [url] in the system browser (a tour this device does not own).
class DeepLinkOpenBrowser extends DeepLinkAction {
  const DeepLinkOpenBrowser(this.url);

  final Uri url;

  @override
  bool operator ==(Object other) =>
      other is DeepLinkOpenBrowser && other.url == url;

  @override
  int get hashCode => Object.hash(DeepLinkOpenBrowser, url);

  @override
  String toString() => 'DeepLinkOpenBrowser($url)';
}

/// Turns incoming deep links into [DeepLinkAction]s.
///
/// A link that arrives with no signed-in user waits in [pending] (the last
/// link wins) and runs when [onAuthChanged] gets a user.
///
/// Two guards keep a create link from stacking capture pages. The guided
/// capture has one controller and one native preview, so a second capture
/// page is not independent:
///
/// * the same link again within [repeatWindow] of its first delivery is a
///   second delivery of one tap, and does nothing;
/// * a create link while [captureOpen] is true does nothing: the running
///   capture keeps its session and its property.
class DeepLinkCoordinator {
  DeepLinkCoordinator({
    required this._currentUser,
    required this._assetsOf,
    required this._perform,
    bool Function()? captureOpen,
    DateTime Function()? now,
  }) : _captureOpen = captureOpen ?? _never,
       _now = now ?? DateTime.now;

  /// A link equal to the last handled link within this time does nothing.
  static const repeatWindow = Duration(seconds: 2);

  final AppUser? Function() _currentUser;
  final Future<List<ScanAsset>> Function(String ownerId) _assetsOf;
  final void Function(DeepLinkAction action) _perform;
  final bool Function() _captureOpen;
  final DateTime Function() _now;

  Uri? _pending;
  Uri? _lastUri;
  DateTime? _lastAt;

  /// The link that waits for a signed-in user, or null.
  Uri? get pending => _pending;

  /// Handles [uri]. A link the app does not handle does nothing; nor does a
  /// repeat of the last link within [repeatWindow].
  Future<void> handle(Uri uri) {
    final at = _now();
    final lastAt = _lastAt;
    if (uri == _lastUri &&
        lastAt != null &&
        at.difference(lastAt) < repeatWindow) {
      return Future.value();
    }
    _lastUri = uri;
    _lastAt = at;
    if (parseDeepLink(uri) != null) CampaignTouch.capture(uri);
    return _run(uri, _currentUser());
  }

  /// Runs the pending link when [user] is signed in. A null [user] keeps it.
  Future<void> onAuthChanged(AppUser? user) async {
    final pending = _pending;
    if (user == null || pending == null) return;
    _pending = null;
    await _run(pending, user);
  }

  Future<void> _run(Uri uri, AppUser? user) async {
    final intent = parseDeepLink(uri);
    if (intent == null) return;
    if (user == null) {
      // Signed out: keep the link and navigate after sign-in.
      _pending = uri;
      return;
    }
    switch (intent) {
      case CreateTourIntent():
        // A capture is open: keep it. A second page would share its
        // controller and its preview, and would not change its property.
        if (_captureOpen()) return;
        // The capture flow checks the property against the user's list.
        _perform(DeepLinkPush(deepLinkLocation(intent)));
      case OpenAssetIntent(:final ref, :final toViewer):
        final all = await _assetsOf(user.id);
        final match = all
            .where((a) => toViewer ? a.remoteTourId == ref : a.shareCode == ref)
            .firstOrNull;
        if (match == null) {
          // Not owned by this device: open the web viewer in the system
          // browser instead of silently ignoring the link.
          _perform(DeepLinkOpenBrowser(deepLinkBrowserUrl(uri)));
        } else if (toViewer) {
          _perform(DeepLinkGo('/asset/${match.id}/view'));
        } else {
          _perform(DeepLinkGo('/asset/${match.id}'));
        }
    }
  }
}

bool _never() => false;
