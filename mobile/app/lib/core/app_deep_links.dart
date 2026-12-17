// The app's deep-link wiring (ExecPlan `ws7-store-readiness.md`, W1):
// `main.dart` and `test/capture_route_test.dart` build the same object.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import 'deep_link_coordinator.dart';
import 'models/models.dart';
import 'router.dart';

/// Connects a [DeepLinkCoordinator] to the router and to the router's own
/// auth state ([AuthNotifier]).
///
/// The coordinator sees no user while the session restores, so a link then
/// waits in `pending`. The pending link runs from a listener on [auth] that
/// is added after the router's own listener (go_router adds it when the
/// router is built), so the redirect knows the user before the link
/// navigates. A link pushed while the redirect still parks the app on
/// `/splash` would be lost at the next frame.
class AppDeepLinks {
  /// Build [router] before this object (read `routerProvider` first).
  AppDeepLinks({
    required GoRouter router,
    required AuthNotifier auth,
    required Future<List<ScanAsset>> Function(String ownerId) assetsOf,
    required Future<void> Function(Uri url) openBrowser,
    bool Function()? isActive,
  }) : _auth = auth {
    coordinator = DeepLinkCoordinator(
      currentUser: () => auth.settledUser,
      assetsOf: assetsOf,
      captureOpen: () => captureOnStack(router),
      perform: (action) {
        // The app widget is gone: navigate nowhere.
        if (isActive != null && !isActive()) return;
        _perform(router, action, openBrowser);
      },
    );
    auth.addListener(_onAuthChanged);
  }

  final AuthNotifier _auth;

  /// The link rules (exposed for tests: `pending`).
  late final DeepLinkCoordinator coordinator;

  /// Handles an incoming link. A failure (for example a store read error)
  /// is logged and the link is dropped.
  void handle(Uri uri) => _guard(coordinator.handle(uri));

  void _onAuthChanged() => _guard(coordinator.onAuthChanged(_auth.settledUser));

  /// Stops following the auth state.
  void dispose() => _auth.removeListener(_onAuthChanged);
}

/// The routes that run the `pano_capture` plugin session. The plugin has
/// one session and one preview, so only one of these can be open.
const captureRoutePaths = {'/capture', '/capture-lab'};

/// True when a capture route ([captureRoutePaths]) is on [router]'s page
/// stack: the base route or a pushed page, at any depth.
bool captureOnStack(GoRouter router) => router
    .routerDelegate
    .currentConfiguration
    .matches
    .any((m) => captureRoutePaths.contains(m.matchedLocation));

void _perform(
  GoRouter router,
  DeepLinkAction action,
  Future<void> Function(Uri url) openBrowser,
) {
  switch (action) {
    case DeepLinkGo(:final location):
      router.go(location);
    case DeepLinkPush(:final location):
      // The future completes when the route pops; nothing waits for it.
      unawaited(router.push<void>(location));
    case DeepLinkOpenBrowser(:final url):
      unawaited(openBrowser(url));
  }
}

void _guard(Future<void> work) {
  unawaited(
    work.catchError((Object e) {
      debugPrint('Could not handle deep link: $e');
    }),
  );
}
