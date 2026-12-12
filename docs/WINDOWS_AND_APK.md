# Windows, VS Code and APK guide

## 1. Install the development tools

- Install Git for Windows, VS Code and the Flutter extension (it installs Dart support).
- Install Flutter **3.38.1** to reproduce the tested SDK, or a compatible later stable release. Put Flutter's `bin` directory on PATH; avoid protected locations such as Program Files. Source analysis and host tests were run with 3.38.1 / Dart 3.10.0; later versions need rechecking.
- Install Android Studio for the Android SDK, platform/build tools, command-line tools and emulator. You can continue coding entirely in VS Code. Use its bundled compatible Java runtime; the project targets Java 17 bytecode.
- Install Python 3.12 (3.11+ recommended), including the Windows `py` launcher.
- After changing PATH, reopen VS Code. In Command Prompt:

```bat
flutter --version
flutter doctor -v
flutter doctor --android-licenses
flutter devices
py -3 --version
```

Read the displayed Android licences before accepting. Resolve Flutter Doctor's **Android toolchain** issues. Xcode and Windows desktop build warnings do not block Android. In Android Studio Device Manager create and start an emulator with a supported Android system image. On a real phone enable Developer options and USB debugging, connect a data cable and accept the debugging prompt. Install its Windows USB driver if needed.

## 2. Start the backend

Open a terminal in `backend`, then run `start_backend.bat`. It creates a private virtual environment, installs pinned dependencies and starts the API on `127.0.0.1:8000`.

Equivalent commands:

```bat
py -3 -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe server.py
```

Leave it open. `http://127.0.0.1:8000/health` should return JSON. `http://127.0.0.1:8000/docs` exposes the interactive API; authorise with the bearer token where requested.

By default the token is `studymate-local-demo` and the persistent database is `backend/data/studymate.db`. To use a different token, set it before starting the server and enter the same value in the app:

```bat
set STUDYMATE_TOKEN=replace-with-your-own-long-random-token
.venv\Scripts\python.exe server.py
```

The displayed default token is for a local assessment demo. It is not a production credential. Do not publish private tokens or database files. Keep the original backend database: each database has a stable identity and the app prevents accidental syncing to a different dataset.

## 3. Run the app

Open a second terminal in `app`:

```bat
flutter pub get
flutter devices
flutter run
```

Use the VS Code bottom status bar to select a device, then F5 as an alternative. Add a task while offline first. Then tap the cloud icon:

| Device | Backend URL | Extra step |
| --- | --- | --- |
| Android Studio emulator | `http://10.0.2.2:8000` | Backend runs on the PC |
| USB Android phone | `http://127.0.0.1:8000` | Run `adb reverse tcp:8000 tcp:8000` |
| Hosted service | Your HTTPS base URL | Deploy persistent backend and configure a private token |

Use **Save connection and sync**, then **Sync now**. The demo token is `studymate-local-demo` unless changed. If Android SDK platform-tools are not on PATH, run `adb.exe` by its full path, usually `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`. For multiple devices use `adb -s DEVICE_ID reverse tcp:8000 tcp:8000`. USB forwarding must be restored after unplugging/restarting the phone. It works with an installed release APK while USB debugging is enabled too.

The Android network security configuration permits HTTP only to `localhost`, `127.0.0.1` and `10.0.2.2`. Arbitrary LAN HTTP IPs are intentionally not enabled. Use USB forwarding for a phone, or HTTPS for a remote server. The Android package includes INTERNET permission in the main manifest, so release builds can sync.

## 4. Generate a release-mode APK

From `app`, run `build_apk.bat`. Or run the four commands in START_HERE. The first native build can take several minutes and needs internet access for Gradle/Android dependencies.

Output:

```text
app/build/app/outputs/flutter-apk/app-release.apk
```

Copy and rename this output to `E251609_StudyMate.apk` for submission. Install it on a phone and test both offline and online behaviour before uploading. `adb install -r build\app\outputs\flutter-apk\app-release.apk` installs it through USB. If signatures conflict with a prior installation, uninstalling loses local data: back up/test first.

Without `android/key.properties`, the included configuration uses the local **debug key for a release-mode assessment build**. This is installable but is not a production signing identity. For a stable personal signing key, continue below. Never treat a debug-signed APK as a Play Store production release.

## 5. Optional own release signing key

Use `keytool` from your JDK. From `app`:

```bat
keytool -genkeypair -v -keystore studymate-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias studymate
```

Enter your own passwords interactively. Create **`app/android/key.properties`**:

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=studymate
storeFile=../../studymate-release.jks
```

The relative store path is resolved from `android/app`. The Gradle script automatically uses this configuration when the file exists. Keep the keystore and passwords privately backed up. Both are excluded from version control. Run `flutter clean`, `flutter pub get`, then `flutter build apk --release` after changing signing. Do not include signing files or secrets in a public repository/submission source archive.

## 6. Share the submission APK

Upload the actual tested APK to your Google Drive. Set General access to **Anyone with the link — Viewer** where CW2 requires it. Open the link in a private browser window to confirm it works. Add that real link to the final report appendix; do the same for the public source repository and demo/presentation. The Python backend is a separate process; the APK does not embed a Python server. Without it, all local study features still work and changes remain pending.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `flutter` not recognised | Add SDK `bin` to PATH; reopen terminal |
| No devices | Start emulator or enable USB debugging/driver; `flutter devices` |
| SDK/licence errors | Android Studio SDK Manager, then `flutter doctor -v` and licences command |
| Connection refused | Keep backend running; use emulator address or USB forwarding |
| Token rejected | Match app token and server `STUDYMATE_TOKEN` |
| Different database warning | Reconnect original backend DB; don't delete local work |
| HTTP blocked on phone | Use USB loopback forwarding or an HTTPS host |
| Pending changes | Disable Work offline, save correct connection, Sync now; inspect conflict cards |
| Native build fails after SDK upgrade | Recheck Doctor, dependency lock and official Android build guide |

Android is the intended assessment target. iOS scaffolding is supplied but no iOS build/device run has been performed; iOS requires a Mac, Xcode, signing and platform networking checks.

Sources checked 29 November 2026: [Flutter VS Code installation](https://docs.flutter.dev/install/with-vs-code), [Android setup](https://docs.flutter.dev/platform-integration/android/setup), [Android build and signing](https://docs.flutter.dev/deployment/android).
