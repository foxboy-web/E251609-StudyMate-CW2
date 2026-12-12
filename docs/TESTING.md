# Testing and validation

Preparation date: 29 November 2026. The final results and platform limits are in VALIDATION.md.

## Automated tests

From `backend` after installing requirements:

```bat
.venv\Scripts\python.exe -m unittest discover -v
```

From `app` after `flutter pub get`:

```bat
flutter analyze
flutter test --reporter expanded
```

The backend suite checks CRUD/persistence, all record kinds, validation, auth, conflict protection, tombstone changefeed, dataset identity, idempotent retries and version/cursor preconditions. The Dart sync suite uses actual temporary SQLite databases, not a simulated storage map. It covers offline persistence/restart, outage retention, successful sync, a lost successful server response, conflict detection and both choices, tombstones, offline delete/restart, stale form rejection, different-dataset protection, priority ranking and invalid data. Adapter tests check HTTP methods, headers, JSON/errors and tombstones. UI tests use an immediate in-memory store to isolate screens from Flutter's fake timer zone; SQLite is independently tested by the sync and HTTP suites.

On Linux, SQLite tests use system `libsqlite3.so.0` (install libsqlite3-0 if absent). The override only runs on Linux; other hosts use the sqlite3 package's normal loader. If your host reports a missing SQLite library, follow that package's platform setup. The application itself uses native sqflite; the FFI library is a dev/test dependency.

## Real Flutter repository → Python HTTP backend test

Use a **fresh temporary backend database**, never a real learner's dataset. In a Command Prompt terminal in `backend`:

```bat
set STUDYMATE_DB=%TEMP%\studymate-test-%RANDOM%.db
set STUDYMATE_TOKEN=studymate-test
.venv\Scripts\python.exe server.py --port 8765
```

In another terminal in `app`:

```bat
flutter test integration_host/rest_roundtrip_test.dart --reporter expanded
```

The test opens two independent temporary SQLite clients. It creates offline, reopens local storage, syncs, pulls to the second client, performs concurrent edits, resolves a409 by keeping device B, pulls the winner and propagates deletion. Stop the temporary server afterwards; do not change the main demo's token/database accidentally. On Unix use environment assignments before `python server.py --port 8765`.

## Android manual checks to perform and record

These are a procedure, **not completed device-test claims**. Record Android version, device/emulator model, Flutter version, date, expected/actual outcome and screenshots.

| Test | Steps | Expected result |
| --- | --- | --- |
| Empty state | Fresh install, open all six screens | Clear empty states; navigation works |
| CRUD | Add subject/task/card/plan/session; edit each; delete test records | Correct values visible and retained after restart |
| Validation | Blank title, zero/negative/non-numeric minutes, very long text | Invalid save prevented, editable draft retained |
| Search/filter | Search task/card; toggle done/open/all and due-only | Matching records only |
| Card review | Reveal answer, select 3 days | Review count increments and due date advances; due-only list hides it |
| Planner | Pick a week/day, add plan, change time | Saved on selected date in time order |
| Goal progress | Add current-week session with linked subject | Goal bar/minutes update; deleted session no longer counts |
| Timer | Start focus, wait, change tabs, return, save | Timer retained across navigation; session persists once saved |
| Offline restart | Turn Work offline on; add, edit and delete; force-close/reopen | Work and pending mutations survive restart |
| Reconnect | Backend running, Work offline off, correct URL/token | Pending clears; inspect backend entries |
| Outage | Stop backend and save | Local save succeeds, error visible, retries while app open |
| Wrong token | Save invalid token | Explicit rejection; pending work retained |
| Conflict | Two devices sync same record, disconnect B, edit on A+sync, edit B+sync | Both copies preserved; explicit choice; chosen state propagates |
| Delete conflict | Device A deletes while B edits old copy offline | Conflict choice can accept deletion or intentionally restore |
| Dataset protection | Attempt sync to a new backend DB | Warning and local data retained; reconnect original |
| Narrow/large text | Small phone, larger system text; rotate | No clipped controls; forms/screens scroll |
| Release install | Build release APK, install, repeat offline/reconnect | Same working behaviour with main INTERNET permission |

The focus timer is intentionally in-memory; killing the app loses an unsaved timer, while saved session records survive. There is no OS background sync claim: reopen the app and sync. A physical USB test requires `adb reverse` again after reconnecting.

## UI preview evidence

`docs/previews/*.png` are actual Flutter widget render captures at 390×844 using Roboto/Material icons and editable sample data. They are useful for layout review, not Android emulator/device screenshots. No native build is implied by them. The six-screen navigation test also runs at phone dimensions.
