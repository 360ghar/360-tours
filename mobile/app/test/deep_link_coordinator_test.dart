import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/deep_link_coordinator.dart';
import 'package:tours360/core/env.dart';
import 'package:tours360/core/models/models.dart';

/// `DeepLinkCoordinator` (ExecPlan `ws7-store-readiness.md`, Validation W1):
/// the pending link while signed out, create links, owned and unowned
/// share and viewer links. The callbacks are fakes that record each call.
void main() {
  const user = AppUser(id: 'u1', email: 'a@example.com');
  final createLink = Uri.parse('https://api.360ghar.com/tours/create/42');

  ScanAsset asset(String id, {String? remoteTourId, String? shareCode}) =>
      ScanAsset(
        id: id,
        ownerId: user.id,
        name: id,
        status: AssetStatus.ready,
        createdAt: DateTime.utc(2026, 12, 17),
        remoteTourId: remoteTourId,
        shareCode: shareCode,
      );

  late AppUser? signedIn;
  late List<ScanAsset> owned;
  late List<String> assetLoads;
  late List<DeepLinkAction> actions;
  late DeepLinkCoordinator c;

  setUp(() {
    signedIn = null;
    owned = [];
    assetLoads = [];
    actions = [];
    c = DeepLinkCoordinator(
      currentUser: () => signedIn,
      assetsOf: (ownerId) async {
        assetLoads.add(ownerId);
        return owned;
      },
      perform: actions.add,
    );
  });

  group('signed out', () {
    test('a create link waits in pending and runs no action', () async {
      await c.handle(createLink);
      expect(actions, isEmpty);
      expect(c.pending, createLink);
    });

    test('sign-in pushes the pending create link and clears it', () async {
      await c.handle(createLink);
      signedIn = user;
      await c.onAuthChanged(user);
      expect(actions, [const DeepLinkPush('/capture?propertyId=42')]);
      expect(c.pending, isNull);
      expect(assetLoads, isEmpty);
    });

    test('the last link wins', () async {
      await c.handle(Uri.parse('tours360://create/7'));
      await c.handle(createLink);
      expect(c.pending, createLink);
      await c.onAuthChanged(user);
      expect(actions, [const DeepLinkPush('/capture?propertyId=42')]);
    });

    test('a sign-out event keeps the pending link', () async {
      await c.handle(createLink);
      await c.onAuthChanged(null);
      expect(c.pending, createLink);
      expect(actions, isEmpty);
    });

    test('a second sign-in event does not run the link again', () async {
      await c.handle(createLink);
      await c.onAuthChanged(user);
      await c.onAuthChanged(user);
      expect(actions, hasLength(1));
    });

    test('an unknown link is not kept', () async {
      await c.handle(Uri.parse('https://example.com/other/x'));
      expect(c.pending, isNull);
      await c.onAuthChanged(user);
      expect(actions, isEmpty);
    });
  });

  group('signed in', () {
    setUp(() => signedIn = user);

    test('a create link pushes /capture with the property and loads no '
        'assets', () async {
      await c.handle(createLink);
      expect(actions, [const DeepLinkPush('/capture?propertyId=42')]);
      expect(assetLoads, isEmpty);
      expect(c.pending, isNull);
    });

    test('tours/create/new pushes /capture with no property', () async {
      await c.handle(Uri.parse('https://api.360ghar.com/tours/create/new'));
      await c.handle(Uri.parse('tours360://create'));
      expect(actions, [
        const DeepLinkPush('/capture'),
        const DeepLinkPush('/capture'),
      ]);
    });

    test('a viewer link of an owned tour goes to its viewer', () async {
      owned = [
        asset('a0', remoteTourId: 'other'),
        asset('a1', remoteTourId: 'tour-9'),
      ];
      await c.handle(Uri.parse('https://api.360ghar.com/tours/view/tour-9'));
      expect(actions, [const DeepLinkGo('/asset/a1/view')]);
      expect(assetLoads, [user.id]);
    });

    test('a share link of an owned tour goes to its detail page', () async {
      owned = [asset('a2', shareCode: 'abc')];
      await c.handle(Uri.parse('tours360://v/abc'));
      expect(actions, [const DeepLinkGo('/asset/a2')]);
    });

    test('a viewer link of a tour this device does not own opens the '
        'rebuilt web URL', () async {
      owned = [asset('a1', remoteTourId: 'tour-1')];
      await c.handle(Uri.parse('https://api.360ghar.com/tours/view/tour-9'));
      expect(actions, [
        DeepLinkOpenBrowser(Uri.parse('${Env.viewerBase}/view/tour-9')),
      ]);
      final url = (actions.single as DeepLinkOpenBrowser).url.toString();
      expect(url.startsWith('https://api.360ghar.com/tours/'), isFalse);
    });

    test('a share link with no match opens the API root share URL', () async {
      await c.handle(Uri.parse('https://api.360ghar.com/tours/v/zz9'));
      expect(actions, [DeepLinkOpenBrowser(Uri.parse('${Env.apiRoot}/v/zz9'))]);
    });

    test('an unknown link does nothing', () async {
      await c.handle(Uri.parse('tours360://settings'));
      await c.handle(Uri.parse('https://api.360ghar.com/tours/other/x'));
      expect(actions, isEmpty);
      expect(assetLoads, isEmpty);
      expect(c.pending, isNull);
    });
  });

  test('actions have value equality', () {
    expect(const DeepLinkGo('/a'), DeepLinkGo('/${'a'}'));
    expect(const DeepLinkGo('/a'), isNot(const DeepLinkPush('/a')));
    expect(
      DeepLinkOpenBrowser(Uri.parse('https://x.test/a')),
      DeepLinkOpenBrowser(Uri.parse('https://x.test/a')),
    );
  });
}
