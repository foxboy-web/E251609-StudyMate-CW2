# StudyMate

A Flutter study organiser with a Python FastAPI backend. Tasks, flashcards, study plans and study sessions are stored locally in SQLite and can be synced with the backend.

## Open the project

Open `StudyMate.code-workspace` in VS Code. [Start here](START_HERE.md) for setup, or follow the [Windows and Android guide](docs/WINDOWS_AND_APK.md).

| Folder | Contents |
| --- | --- |
| `app/` | Flutter client, Android and iOS project files, and tests |
| `backend/` | FastAPI service, dependencies, launch scripts and tests |
| `docs/` | API details, architecture, setup and test evidence |

## Build the Android APK on Windows

With Flutter and the Android toolchain installed, run these commands in PowerShell from the folder containing `app` and `backend`:

```powershell
cd .\app
flutter pub get
flutter build apk --release
```

The APK is written to `app/build/app/outputs/flutter-apk/app-release.apk` relative to the project root. This source package includes the Android network configuration fix for the three local demo hosts. The APK is distributed separately.
