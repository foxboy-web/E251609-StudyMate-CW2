# Architecture and sync design

## Layers

```mermaid
flowchart TD
  UI["Six Flutter screens + custom priority deck"] --> C["StudyController / Provider"]
  C --> R["StudyRepository"]
  R --> L["LocalStore / SQLite"]
  R --> H["RestApi / HTTP"]
  H --> B["FastAPI / server SQLite"]
```

Widgets render controller state; the controller coordinates loading, saves, errors and syncing. The repository validates data and coordinates the durable local outbox with the remote API. REST and SQLite implementation details stay out of screen code. The five record kinds share a typed envelope and per-kind validated payload. `Provider` supplies one ChangeNotifier above MaterialApp, including pushed editor/settings routes.

## Local-first behaviour

```mermaid
flowchart TD
  E["Create / edit / delete"] --> L["SQLite transaction: payload + dirty flag + mutation UUID"]
  L --> U["Refresh UI immediately"]
  U --> N{"Sync configured and available?"}
  N -->|No| Q["Keep durable pending change"]
  N -->|Yes| S["Check backend dataset identity"]
  S --> P["Push queued mutations with version preconditions"]
  P --> V{"Server version matches?"}
  V -->|Yes| A["Acknowledge response in SQLite"]
  V -->|No| C["Preserve both copies; ask user to choose"]
  A --> F["Pull changefeed; atomically store records + cursor"]
  C --> F
```

A queued entry carries its last acknowledged server version, `dirty`, a persistent mutation UUID and local revision counter. Repeated edits before sync coalesce into the latest payload. Deletes are durable tombstones rather than immediate erasure. A cursor retrieves changed records including tombstones.

Sync checks the dataset identity before pushing. It retries pending writes **before applying the downloaded changes**, which recovers a successful server write whose response was lost. The server stores idempotent mutation responses; retrying the same operation UUID returns the prior success rather than duplicating a record. Each write and idempotency entry is committed in one server transaction.

Updates/deletes require `If-Match` equal to the current version. On a conflict the local payload remains unchanged and the server copy is stored alongside it. The settings page offers **Use server copy** or **Keep device copy** after showing both. Keeping the device copy rebases on the remote version and queues a new mutation; another server edit can still produce a new conflict. Accepting a server tombstone hides the record; keeping an edited device copy can restore a deleted remote record intentionally. Conflict records cannot be silently edited away.

Local revisions reject stale editor forms. Late acknowledgements retain newer local changes. Changefeed merging and cursor advancement share a local transaction; a crash cannot advance the cursor without applying its records. The client checks the dataset again after pushing. It does not silently upload a learner's data to a replacement database.

Retries run after a save, app resume and every 30 seconds **while the app is running**, plus the manual Sync now button. Work offline disables network sync. No background service, OS job scheduler, real-time socket or connectivity plugin is claimed. A failed sync keeps local changes and displays an error. Changing a due date is based on calendar dates, not server clocks.

## Data

Every record: `id` UUID, `kind`, `data`, monotonic server `version`, `deleted`; server also stores change sequence `seq`. Local records add `dirty`, `mutation_id`, `revision` and nullable conflict JSON. Settings store connection, dataset identity, cursor, last successful sync and offline-mode state.

| Kind | Payload fields |
| --- | --- |
| subject | title, color, goal (weekly minutes) |
| task | title, subjectId, due, priority, done, notes |
| card | question, answer, subjectId, due, reviews |
| session | title, subjectId, date, minutes, notes |
| plan | title, subjectId, date, time, minutes |

Dates are YYYY-MM-DD, times HH:MM, subjectId may be empty. Titles/questions <=200 characters; answers/notes <=2000. Goal 1–10080; session/plan minutes 1–1440; reviews 0–1000000. Client and server reject unknown/missing fields. Subject deletion does not cascade: associated work is retained and displays **Subject removed**. The editor can reassign it. Server subject references are UUID-validated but deliberately not enforced as foreign keys, so offline records can arrive independently.

## RevisionPriorityDeck

`domain/entry.dart` computes a deterministic urgency score: overdue =100+min(30, overdue days), due today=90, within2 days=70, within7=40, later=10. Task priority adds15/7/0 for high/medium/low. Due cards add5; future cards and completed/deleted tasks are excluded. Default sorting uses score descending and UUID for ties. The **Reviews first** control adds30 to card scores. Four actionable items show why they are ranked and open the relevant editor/review flow. This is a transparent prioritisation heuristic, not a learning-science or AI prediction claim.

## Packages and rationale

| Package | Use |
| --- | --- |
| provider 6.1.5+1 | shared controller state and widget rebuilds |
| sqflite 2.4.2 | transactional native SQLite cache/outbox |
| http 1.5.0 | injectable REST adapter with timeouts |
| intl 0.20.2 | readable calendar dates |
| path 1.9.1 | portable database path |
| flutter_test / flutter_lints | host widget/unit checks and analysis |
| sqflite_common_ffi 2.3.6 + sqlite3 2.9.4 | actual SQLite in host tests |
| FastAPI 0.141.1 / Uvicorn 0.52.1 | validated REST routes / HTTP server |
| httpx 0.28.1 | backend test client |

`pubspec.lock` records the resolved Dart dependency graph. Backend direct dependencies are pinned in requirements.txt; Python transitive dependencies are resolved by pip.

## Scope and limitations

This is a single-learner local demonstration with one shared dataset/token per backend, not multi-user authentication. Tokens and study data are stored in the app's private SQLite database without application-level encryption; no password account system exists. The local demo uses restricted loopback HTTP. A public deployment needs HTTPS, a strong private token, proper user accounts/authorisation and persistent storage/backups. The server serialises writes and retains tombstones/idempotency history indefinitely; pagination, cleanup and large-scale performance are future work. The focus timer runs in memory and is lost on app termination; saved session records persist. No notifications, alarms or background reminders are implemented. The APK needs a reachable separate backend for sync; offline features do not depend on it.

References: [Flutter offline-first](https://docs.flutter.dev/app-architecture/design-patterns/offline-first), [Provider](https://pub.dev/packages/provider), [sqflite](https://pub.dev/packages/sqflite), [http](https://pub.dev/packages/http/versions/1.5.0), [FastAPI](https://fastapi.tiangolo.com/tutorial/first-steps/). Accessed 29 November 2026.
