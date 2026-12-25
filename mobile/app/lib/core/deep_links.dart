// Pure deep-link parsing for the app's share, viewer and create URLs. Kept
// free of platform channels so the routing logic is unit-testable.
//
// Recognized shapes (path segments; an http(s) link may start with one
// `tours` segment, e.g. https://api.360ghar.com/tours/create/42):
//   v/{shareCode}         → open the matching asset (share link)
//   view/{tourId}         → open the pano viewer
//   view3d/{tourId}       → legacy 3D link, falls back to the pano viewer
//   create[/{propertyId}] → open the capture flow ("Create 360 tour"); the id
//                           `new`, no id or a bad id → no property
//
// Links the device does not own fall back to the system browser via
// [deepLinkBrowserUrl]. Create links never go to the browser.

import 'env.dart';

/// A parsed deep link that the app handles.
sealed class DeepLinkIntent {
  const DeepLinkIntent();
}

/// A deep link targeting an asset owned by this device.
class OpenAssetIntent extends DeepLinkIntent {
  const OpenAssetIntent({required this.ref, required this.toViewer});

  /// Share code (for `v`) or remote tour id (for `view`/`view3d`).
  final String ref;

  /// True for viewer links (`view`/`view3d`); false for share links (`v`),
  /// which land on the asset detail screen.
  final bool toViewer;

  @override
  bool operator ==(Object other) =>
      other is OpenAssetIntent &&
      other.ref == ref &&
      other.toViewer == toViewer;

  @override
  int get hashCode => Object.hash(ref, toViewer);

  @override
  String toString() => 'OpenAssetIntent(ref: $ref, toViewer: $toViewer)';
}

/// "Create 360 tour": open the capture flow, with [propertyId] preselected
/// when it is set (ExecPlan `ws7-store-readiness.md`, W1).
class CreateTourIntent extends DeepLinkIntent {
  const CreateTourIntent({this.propertyId});

  /// The property to link the new tour to, or null for no property.
  final int? propertyId;

  @override
  bool operator ==(Object other) =>
      other is CreateTourIntent && other.propertyId == propertyId;

  @override
  int get hashCode => propertyId.hashCode;

  @override
  String toString() => 'CreateTourIntent(propertyId: $propertyId)';
}

const _routeKeywords = {'v', 'view', 'view3d', 'create'};

/// The leading path segment that the backend deep-link registry gives the
/// tours app (`https://api.360ghar.com/tours/...`).
const _toursPrefix = 'tours';

bool _isHttp(Uri uri) => uri.scheme == 'http' || uri.scheme == 'https';

/// Non-empty path segments of [uri].
List<String> _pathOf(Uri uri) {
  try {
    return uri.pathSegments.where((s) => s.isNotEmpty).toList();
  } on FormatException {
    return const []; // for example `%FF`, which is not UTF-8
  }
}

/// Path segments of a deep-link URI. Custom-scheme links (e.g.
/// `tours360://view/{id}`) carry the route in the host, so a route-looking
/// host is folded into the segment list; https universal links
/// (`https://…/view/{id}`) already have it in the path, after an optional
/// leading `tours` segment, which is removed.
List<String> _segments(Uri uri) {
  final path = _pathOf(uri);
  if (_isHttp(uri)) {
    if (path.isNotEmpty && path.first == _toursPrefix) return path.sublist(1);
    return path;
  }
  if (_routeKeywords.contains(uri.host)) return [uri.host, ...path];
  return path;
}

final _digits = RegExp(r'^[0-9]+$');

/// A positive integer property id, or null (`new`, a sign, hex, zero, or a
/// value too large for an int).
int? _propertyIdOf(String? segment) {
  if (segment == null || !_digits.hasMatch(segment)) return null;
  final id = int.tryParse(segment);
  return (id != null && id > 0) ? id : null;
}

/// Parses a deep-link URI into a navigation intent, or returns null for
/// links the app does not handle.
DeepLinkIntent? parseDeepLink(Uri uri) {
  final segments = _segments(uri);
  if (segments.isEmpty) return null;
  if (segments[0] == 'create') {
    // A bad id must not block capture: open the flow and link nothing.
    return CreateTourIntent(
      propertyId: _propertyIdOf(segments.length > 1 ? segments[1] : null),
    );
  }
  if (segments.length < 2) return null;
  switch (segments[0]) {
    case 'v':
      return OpenAssetIntent(ref: segments[1], toViewer: false);
    case 'view':
    case 'view3d':
      // Legacy 3D links open the same panorama viewer.
      return OpenAssetIntent(ref: segments[1], toViewer: true);
  }
  return null;
}

/// The app route for a create link: `/capture`, or
/// `/capture?propertyId=<n>` when the link names a property.
String deepLinkLocation(CreateTourIntent intent) {
  final id = intent.propertyId;
  return id == null ? '/capture' : '/capture?propertyId=$id';
}

/// The public web URL for a deep-link URI, used to open a tour the device
/// does not own in the system browser. Never used for a create link.
///
/// An http(s) link whose path starts with `tours` is rebuilt from the
/// segments after it. It never comes back unchanged: Android opens
/// `https://api.360ghar.com/tours/...` in this app (verified app link), so
/// the same URL would launch the app again in a loop. Other http(s) URIs
/// pass through unchanged; custom-scheme URIs are rebuilt from their
/// segments.
Uri deepLinkBrowserUrl(Uri uri) {
  if (_isHttp(uri)) {
    final path = _pathOf(uri);
    if (path.isEmpty || path.first != _toursPrefix) return uri;
    return _rebuilt(path.sublist(1)) ?? Uri.parse(Env.viewerBase);
  }
  return _rebuilt(_segments(uri)) ?? uri;
}

/// The web URL for route [segments], or null when they name no tour.
Uri? _rebuilt(List<String> segments) {
  if (segments.length < 2) return null;
  switch (segments[0]) {
    case 'v':
      return Uri.parse('${Env.apiRoot}/v/${segments[1]}');
    case 'view':
    case 'view3d':
      // Legacy 3D links fall back to the panorama viewer URL.
      return Uri.parse('${Env.viewerBase}/view/${segments[1]}');
  }
  return null;
}
