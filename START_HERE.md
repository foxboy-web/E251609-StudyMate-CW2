# StudyMate — CW2

**Student:** M.S.B.MARJAN  
**ESOFT ID:** E251609  
**Prepared:** 29 November 2026  
**Domain:** Education and Learning (digit sum 23; remainder 3).

A minimalist Flutter study organiser with a working Python REST backend, local SQLite storage and explicit conflict resolution. This is the new CW2 project; it is separate from HealthMate.

## Open in Visual Studio Code

1. Extract this entire folder to a simple location, for example `C:\Projects\StudyMate`.
2. Open `StudyMate.code-workspace` in VS Code. Install its recommended Flutter, Dart and Python extensions.
3. Follow [Windows setup](docs/WINDOWS_AND_APK.md) to install Flutter, Android tools and Python.
4. In a **Command Prompt** terminal, run:

```bat
cd backend
start_backend.bat
```

Keep this terminal running. Check `http://127.0.0.1:8000/health` in a browser.

5. Open a second terminal inside `app`:

```bat
flutter pub get
flutter devices
flutter run
```

Select an Android emulator or connected phone. Chrome/Windows desktop targets are not configured: the app uses native sqflite.

6. The app already works offline. For online sync, tap the cloud icon, set the connection and tap **Save connection and sync**, then **Sync now**. Android emulator URL: `http://10.0.2.2:8000`; token: `studymate-local-demo`. A USB phone needs the `adb reverse` steps in the Windows guide.
7. The overview's **Try sample data** fills an empty database with editable examples. It only appears before any records are added. Samples are optional and count as pending local changes until synced.

## Features

| Screen | Working features |
| --- | --- |
| Overview | Open-task/due-card/today-minute statistics, seven-day activity chart, custom RevisionPriorityDeck |
| Tasks | Create/edit/delete, due date, subject, priority, completion, search and status filters |
| Flashcards | Create/edit/delete, search, due filter, reveal answers, schedule next review in 1/3/7 days |
| Weekly planner | Week/day selection and editable timed study plans |
| Subjects | Create/edit/delete, colour, weekly study goals, completed minutes and open-task count |
| Study sessions | Manual records, duration/date/notes and foreground focus timer |

The cloud settings page is additional to these six functional screens. No login is required for this single-learner demonstration.

## Get the APK

From `app`, run `build_apk.bat`, or:

```bat
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Output: **`app\build\app\outputs\flutter-apk\app-release.apk`**. See [the full APK and signing guide](docs/WINDOWS_AND_APK.md). The archive contains source, not a prebuilt APK. Android SDK/device builds were not available in the preparation environment.

## Project contents

- `app/lib/domain`: record model, validation, ranking algorithm.
- `app/lib/data`: SQLite, HTTP adapter and sync repository.
- `app/lib/presentation`: Provider controller, six screens, forms, custom component and conflict choices.
- `backend/server.py`: authenticated FastAPI CRUD and persistent SQLite changefeed.
- `app/test`, `app/integration_host`, `backend/test_server.py`: automated checks.
- `docs`: architecture, API, testing, coursework/demo notes and preview renders.

## Read before submission

This is a working starter implementation prepared with AI assistance. Read, adapt and understand the code, record your own reasoning and acknowledge assistance according to CW2. The final coursework report, actual Android evidence, public repository, APK hosting link and recorded presentation/video must reflect your real work. There are no invented URLs, commit history, native screenshots or device-test claims in this package. See [CW2 evidence checklist](docs/CW2_AND_DEMO.md).
