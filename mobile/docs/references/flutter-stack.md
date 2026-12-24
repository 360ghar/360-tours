# Reference: Flutter stack

Tours uses Flutter 3.50.4 and the official `material_ui` package. The
`pano_capture` plugin pins Pigeon 26.3.4. The Android build uses JDK 21
and compile SDK 37. See [native plugins](native-plugins.md).

The P1 Android checks use Gradle 9.5.0, Android Gradle Plugin (AGP)
9.2.1 and Kotlin 2.4.10. Flutter warns that future SDKs will require
AGP 9.3.1 and Kotlin 2.4.20 or later. AGP also warns that the
`android.builtInKotlin=false` and `android.newDsl=false` compatibility
options will be removed in AGP 10. Retest the CameraX plugin, app APK
and JVM suite when migrating.

| Piece | Package / location | Role |
|-------|-------------------|------|
| State / DI | `flutter_riverpod` | Providers + overrides in main |
| Routing | `go_router` | Auth redirect + feature routes |
| HTTP | `dio` | Owner-scoped backend client and bare R2 and Cloudinary uploads |
| Auth | `supabase_flutter`, `google_sign_in`, `sign_in_with_apple` | Identity |
| Camera | `camera`, `sensors_plus`, `permission_handler` | Capture |
| Gallery | `file_picker` | System Photos and Files, original byte streams |
| Stitch | `opencv_dart`, `image` | Device stitch + naive compositing |
| Web | `webview_flutter` | Viewer |
| Connectivity | `connectivity_plus` | Queue pump |
| Share | `share_plus`, `url_launcher` | Share sheet / links |
| Storage | `path_provider`, `shared_preferences`, custom `LocalStore` | Files + JSON |
| Deep links | `app_links` | Incoming URLs |

## Commands

```sh
cd app
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

## Analyzer

`app/analysis_options.yaml` includes `package:flutter_lints/flutter.yaml`. Prefer rules that already match codebase style (single-quoted imports).
