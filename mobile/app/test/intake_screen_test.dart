import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/features/intake/data/intake_picker.dart';
import 'package:tours360/features/intake/presentation/intake_screen.dart';

import 'fakes.dart';
import 'support/capture_entry_overrides.dart' show pumpUntil;
import 'support/l10n_app.dart';

class _Picker implements IntakePicker {
  int photos = 0, files = 0;
  List<PickedFile> picked = [];
  Completer<List<PickedFile>>? wait;
  bool fail = false;

  @override
  Future<List<PickedFile>> pickPhotos() async {
    photos++;
    if (fail) throw const FileSystemException('secret path /private/file.jpg');
    return await wait?.future ?? picked;
  }

  @override
  Future<List<PickedFile>> pickFiles() async {
    files++;
    return picked;
  }
}

PickedFile _image(String name, int w, int h) {
  final bytes = img.encodeJpg(img.Image(width: w, height: h));
  return PickedFile(
    name: name,
    sizeBytes: bytes.length,
    openRead: () => Stream.value(bytes),
  );
}

void main() {
  late Directory docs;
  late _Picker picker;
  late FakeAuthRepository auth;
  late StreamController<AppUser?> events;
  const owner = AppUser(id: 'first', email: 'owner@example.com');
  setUp(() {
    docs = Directory.systemTemp.createTempSync('gallery');
    picker = _Picker();
    events = StreamController.broadcast();
    auth = FakeAuthRepository(user: owner, events: events.stream);
  });
  tearDown(() async {
    await events.close();
    docs.deleteSync(recursive: true);
  });

  Future<void> open(
    WidgetTester tester, {
    bool hi = false,
    bool accept = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(460, 1080);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      localizedApp(
        locale: Locale(hi ? 'hi' : 'en'),
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          documentsDirProvider.overrideWithValue(docs),
          intakePickerProvider.overrideWithValue(picker),
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const IntakeScreen()),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    if (accept) {
      await tester.tap(find.byKey(const Key('intake-consent-accept')));
      await tester.pumpAndSettle();
    }
  }

  Iterable<File> copies() => docs
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => !f.path.endsWith('.draft.json'));
  Finder getButton(String key) => find.byKey(Key('intake-$key'));

  for (final hi in [false, true]) {
    testWidgets(
      'consent in ${hi ? "Hindi" : "English"} can be declined before any pick',
      (tester) async {
        await open(tester, hi: hi, accept: false);
        expect(find.textContaining('EXIF'), findsOneWidget);
        expect(find.textContaining(hi ? 'क्रेडिट' : 'credits'), findsOneWidget);
        expect(
          find.textContaining(hi ? 'अनुमति' : 'permission'),
          findsOneWidget,
        );
        expect(getButton('photos'), findsNothing);
        await tester.tap(getButton('consent-decline'));
        await tester.pumpAndSettle();
        expect(find.text('open'), findsOneWidget);
        expect(picker.photos + picker.files, 0);
        expect(copies(), isEmpty);
      },
    );

    testWidgets(
      'both pickers, verdicts and removal in ${hi ? "Hindi" : "English"}',
      (tester) async {
        await open(tester, hi: hi);
        picker.picked = [
          _image('full.jpg', 40, 20),
          _image('partial.jpg', 50, 20),
          _image('square.jpg', 20, 20),
        ];
        await tester.tap(getButton('photos'));
        await pumpUntil(
          tester,
          () => find.text('square.jpg').evaluate().isNotEmpty,
        );
        expect(picker.photos, 1);
        expect(
          find.text(hi ? 'पूरा 360° फ़ोटो' : 'Full 360° photo'),
          findsOneWidget,
        );
        expect(
          find.text(hi ? 'आंशिक पैनोरमा' : 'Partial panorama'),
          findsOneWidget,
        );
        expect(
          find.text(hi ? 'यह पैनोरमा नहीं है' : 'Not a panorama'),
          findsOneWidget,
        );
        expect(copies(), hasLength(2));
        picker.picked = [
          _image('raw.INSP', 40, 20),
          PickedFile(
            name: 'maybe.heic',
            openRead: () => Stream.value([1, 2, 3]),
          ),
        ];
        await tester.tap(getButton('files'));
        await pumpUntil(
          tester,
          () => find.text('maybe.heic').evaluate().isNotEmpty,
        );
        expect(picker.files, 1);
        expect(
          find.text(
            hi
                ? 'पहले Insta360 ऐप से 360 फ़ोटो के रूप में एक्सपोर्ट करें'
                : 'Export as 360 photo from the Insta360 app first',
          ),
          findsOneWidget,
        );
        expect(
          find.text(hi ? 'अपलोड पर जाँच होगी' : 'Check on upload'),
          findsOneWidget,
        );
        expect(
          find.text(hi ? '3 फ़ोटो अपलोड करें' : 'Upload 3 photos'),
          findsOneWidget,
        );
        expect(
          tester.widget<FilledButton>(getButton('upload')).onPressed,
          isNotNull,
        );
        expect(copies(), hasLength(3));
        await tester.tap(getButton('remove-1'));
        await tester.pump();
        expect(find.text('full.jpg'), findsNothing);
        expect(copies(), hasLength(2));
        expect(
          find.text(hi ? '2 फ़ोटो अपलोड करें' : 'Upload 2 photos'),
          findsOneWidget,
        );
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
        await tester.pump();
        expect(copies(), isEmpty);
      },
    );
  }

  testWidgets(
    'picker cancellation is quiet and a provider error hides path details',
    (tester) async {
      await open(tester);
      await tester.tap(getButton('photos'));
      await tester.pumpAndSettle();
      expect(copies(), isEmpty);
      expect(
        find.textContaining('could not', findRichText: true),
        findsNothing,
      );
      picker.fail = true;
      await tester.tap(getButton('photos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('/private'), findsNothing);
      expect(
        find.text('Could not read the selected photo. Try again.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a late result after an account change never appears or creates files',
    (tester) async {
      await open(tester);
      picker.wait = Completer<List<PickedFile>>();
      await tester.tap(getButton('photos'));
      await tester.pump();
      expect(
        tester.widget<OutlinedButton>(getButton('files')).onPressed,
        isNull,
      );
      auth.user = const AppUser(id: 'second', email: 'other@example.com');
      events.add(auth.user);
      await tester.pump();
      picker.wait!.complete([_image('late.jpg', 40, 20)]);
      await tester.pumpAndSettle();
      expect(copies(), isEmpty);
      expect(find.text('late.jpg'), findsNothing);
      expect(getButton('photos'), findsNothing);
    },
  );

  testWidgets(
    'one bad file keeps valid files and a second owner never sees the list',
    (tester) async {
      await open(tester);
      picker.picked = [
        PickedFile(
          name: 'missing.jpg',
          openRead: () => Stream.error(const FileSystemException('missing')),
        ),
        _image('ok.jpg', 40, 20),
      ];
      await tester.tap(getButton('files'));
      await pumpUntil(tester, () => find.text('ok.jpg').evaluate().isNotEmpty);
      expect(
        find.text('Could not read the selected photo. Try again.'),
        findsOneWidget,
      );
      expect(copies(), hasLength(1));
      auth.user = null;
      events.add(null);
      await tester.pumpAndSettle();
      expect(find.text('ok.jpg'), findsNothing);
      expect(copies(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
