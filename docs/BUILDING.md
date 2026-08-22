# Building huahua-buzz-mobile

How to build, test, and release the Android APK from this repo.

## Environment

| Tool | Version | Notes |
|---|---|---|
| Flutter | 3.41.x | Verified with 3.41.7 |
| Dart | 3.11.x | Ships with Flutter |
| Android SDK | Flutter default | `compileSdk`/`targetSdk` follow `flutter.compileSdkVersion`; installed via Android Studio or command line |
| Java | JDK 17+ | Required by the Android Gradle Plugin |

Check your setup with:

```bash
flutter doctor
```

## Get dependencies

```bash
flutter pub get
```

## Run (debug)

```bash
flutter run
```

Debug builds keep the upstream production app identity (`xyz.block.buzz.mobile`).

To pair with a self-hosted relay on your local network, add the debug-only switch:

```bash
flutter run --dart-define=ALLOW_PRIVATE_RELAY=true
```

## Checks

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

## Build APK

```bash
# Debug APK (no signing required)
flutter build apk --debug

# Release APK (signed — see below)
flutter build apk --release
```

Output paths:

- Debug: `build/app/outputs/flutter-apk/app-debug.apk`
- Release: `build/app/outputs/flutter-apk/app-release.apk`

## Release signing

Release builds fail unless all upload-key inputs are supplied through environment variables:

| Variable | Meaning |
|---|---|
| `BUZZ_ANDROID_UPLOAD_KEYSTORE_PATH` | Absolute path to a keystore file **outside** the repository |
| `BUZZ_ANDROID_UPLOAD_KEYSTORE_PASSWORD` | Keystore password |
| `BUZZ_ANDROID_UPLOAD_KEY_ALIAS` | Upload key alias |
| `BUZZ_ANDROID_UPLOAD_KEY_PASSWORD` | Upload key password |

Debug builds never need these variables.

If you sign through a central APK Signer service instead of a local upload keystore, set `BUZZ_ANDROID_RELEASE_SIGNING=external`. That mode produces an unsigned release bundle and refuses to run if any `BUZZ_ANDROID_UPLOAD_*` value is also set.

## Optional: package mirrors (China mainland)

By default, `flutter pub` uses `pub.dev` and Google's storage. On networks where these are slow, you can point Flutter at a mirror **for your local session only** — never commit this configuration:

```bash
# Tencent mirror
export PUB_HOSTED_URL=https://mirrors.cloud.tencent.com/dart-pub
export FLUTTER_STORAGE_BASE_URL=https://mirrors.cloud.tencent.com/flutter

# Aliyun mirror (alternative)
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

The Gradle wrapper fetches from official sources; do not change the `distributionUrl` or Maven repositories in this repo — keep any local mirror overrides in your personal global Gradle configuration instead.

## Repository hygiene rules

These are release blockers — CI-worthy checks a local `flutter build` will not catch:

- **No absolute local paths** in tracked files (Gradle configs, IDE files, scripts).
- **No mirror overrides** in `pubspec.yaml`, Gradle, or wrapper files.
- `ALLOW_PRIVATE_RELAY=true` must never appear in a committed build config; it is a local, per-invocation `--dart-define` only.

## Versioning

Version `0.4.11+1` is this repository's own version sequence (M0-5), following upstream's naming style — the imported baseline is an upstream `main`-branch snapshot at commit `7ff5fc31`, not the `v0.4.11` tag. The version lives in `pubspec.yaml` and drives both the app UI and the APK.
