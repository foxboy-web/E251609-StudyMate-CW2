# Validation record — 29 November 2026

The following checks were actually run against the delivered implementation in the preparation environment.

| Check | Observed result |
| --- | --- |
| Flutter analysis | No issues found |
| Flutter automated suite | 25 passed: 14 sync/domain, 5 HTTP adapter and 6 UI tests |
| Python backend suite | 10 passed |
| Real HTTP cross-client test | 1 passed using two real SQLite clients against a running FastAPI server |
| UI render review | Six actual Flutter widget renders reviewed at 390×844 |
| Small screen/large text | Six-screen navigation checked at 320×740 with 1.3 text scale |
| Android release build attempt | Blocked: No Android SDK found; no APK produced |
| Android device/emulator installation | Not performed |
| iOS native build/device test | Not performed |

**Total automated functional tests: 36 passed.** These are host/backend results, not a claim of Android-native integration coverage. Raw outputs are included in `docs/evidence`. A temporary visual-capture harness produced the previews and was removed from the normal test suite; its extra render test is not counted above.

Environment: Linux x86_64, Flutter 3.38.1, Dart 3.10.0, Python 3.12. Host SQLite testing used libsqlite3.so.0. Dart dependencies are recorded in pubspec.lock; direct Python dependencies in requirements.txt. Newer compatible package versions may be available; these pinned versions were used for this result. Windows setup/build scripts are provided but were not executed on Windows here.

The backend tests emit a Starlette deprecation warning about using the httpx test-client transport. All ten tests pass with the pinned dependencies. This warning concerns the development test transport; it is not a failed API request.

## Issues found and corrected

- A lost network reply after a successful server create could appear to be a conflict if the app merged incoming changes before retrying its queued mutation. Sync now handshakes first, retries stable mutation UUIDs, then applies the fresh changefeed. A regression test verifies one remote create and no false conflict.
- Native SQLite requires real asynchronous scheduling, while Flutter widget tests control time. Repository/database persistence is tested with actual SQLite separately; UI tests use a fast injected store to verify interactions without a false timer-zone deadlock.
- The small-screen/large-text check exposed overflow in the app-bar title and fixed-height drawer. The title now flexes/ellipsises and the drawer scrolls. The regression check passes across all six screens.
- The planner initially hid later weekdays in a horizontal strip. Date choices now wrap so the selected day remains visible on a phone.
- Remote payload validation now rejects malformed data before screens render it. Local revision checks reject stale editor forms rather than overwriting newer work.

## Remaining work for final submission

Build/install the release APK on an Android SDK-equipped computer and complete the manual checks in TESTING.md. Capture actual device evidence, review/adapt the app, write the final report, produce the ten-minute presentation/demo and add genuine accessible APK/source/video links. No Android build, signed production deployment, remote hosting, public source repository, final report or presentation recording is claimed by this package.
