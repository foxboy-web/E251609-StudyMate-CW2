# CW2 preparation and evidence

Student: M.S.B.MARJAN — E251609. Project: StudyMate. Domain: Education and Learning. Date: 29 November 2026.

The app/backend source is prepared. This checklist separates it from the final assessed report and evidence that must be produced after an actual Android run.

| CW2 requirement | Current implementation / next evidence |
| --- | --- |
| Flutter/Dart and state management | Flutter, Provider ChangeNotifier; explain controller lifecycle |
| At least five functional screens excluding auth | Six: overview, tasks, cards, planner, subjects, sessions |
| Backend CRUD | FastAPI, SQLite, authenticated GET/POST/PUT/DELETE; show real calls |
| Offline capability and sync | SQLite outbox, durable deletes, version conflicts, retry IDs and cursor |
| Custom component | RevisionPriorityDeck; explain scoring and review preference |
| Architecture and diagrams | docs/ARCHITECTURE.md; adapt and explain in own words |
| Tests | Automated host/backend evidence in TESTING.md; add own Android manual evidence |
| Report | Write final PDF using CW2's Times New Roman 16/14/11 requirements |
| Genuine Git history | Start now, make real commits as you study and modify; never backdate/fabricate |
| APK | Build and test on your Android device, then upload the actual output |
| Presentation | Record the required final 10-minute presentation with demo/code walkthrough |

## Suggested report structure

1. Cover: StudyMate; M.S.B.MARJAN; E251609; submission date (use actual submission date).
2. Domain calculation and problem: scattered deadlines, unplanned revision and unreliable connectivity.
3. Scope/objectives: six-screen organiser, CRUD, local-first storage, conflict choices and accessible minimalist UI.
4. Analysis/design: user stories, functional/nonfunctional requirements, screen flow, real wireframes and data model.
5. Architecture: layered classes, Provider ownership, backend and sync diagrams. Explain why SQLite and API versions were chosen.
6. Implementation: representative Dart/Python snippets with actual paths; custom component; validation; API requests/responses; package table.
7. Testing/validation: at least three meaningful tests (the package supplies more), actual results, failures/fixes, real Android screenshots and offline/reconnect steps.
8. Critical review: single-user scope, no background sync, token storage, timer limitations, backend lifecycle, performance and proposed improvements.
9. Harvard-style references and accurate AI acknowledgement.
10. Appendices A–E below.

Do not copy host preview renders into the report as Android device screenshots. They are real Flutter widget renders using sample data, labelled accordingly in docs/previews. Capture the final Android version yourself after running the app.

## Ten-minute presentation outline

| Time | Content | Concrete evidence |
| --- | --- | --- |
| 0:00–1:00 | Problem, audience and Education/Learning domain | ID calculation and simple use case |
| 1:00–2:00 | Screen/features overview and minimalist design | App navigation across six screens |
| 2:00–3:00 | Architecture/state | Controller → repository → SQLite/API diagram |
| 3:00–5:00 | Live CRUD demo | Add subject/task, edit, complete, search and delete |
| 5:00–6:15 | Offline/reconnect | Work offline, add task, restart, reconnect, show pending clears |
| 6:15–7:15 | Custom component and learning features | Ranking reason, Reviews first, reveal/reschedule card, planner |
| 7:15–8:30 | Code walkthrough | entry.dart scoring, local_store.dart transaction, repository.dart sync, server.py version check |
| 8:30–9:15 | Validation | Tests and actual device results; include a conflict if time permits |
| 9:15–10:00 | Limitations, reflection, next steps | Honest scope and what you changed/learned |

Practise to the actual 10-minute requirement in the brief. Record your own voice and working app. Show the backend terminal and data where useful. No recording or completed presentation is claimed by this source package.

## Submission appendix checklist

- **Appendix A:** real demonstration video URL, verify accessible to assessor.
- **Appendix B:** real release APK Google Drive URL, Anyone with link — Viewer as specified.
- **Appendix C:** public GitHub/GitLab/Bitbucket source URL with genuine development commits.
- **Appendix D:** actual presentation/slides or presentation recording URL as required.
- **Appendix E:** extra evidence such as actual tests, API results, screenshots and additional documentation.

The source ZIP is a starting package, not a substitute for the report, tested APK or public links. Review the original CW2 brief before final submission and follow its exact naming/upload rules.

## Honest version control workflow

From the project root after extracting:

```bat
git init
git add .
git commit -m "Add StudyMate starter app and REST backend"
```

Then make and test your own changes in small logical commits with meaningful messages. Add your own remote and push. Existing starter code can be acknowledged in the first commit; do not manufacture a long retrospective history. Review `git status` to ensure no database, token, key.properties or keystore enters a public commit.

## AI assistance acknowledgement draft

“OpenAI ChatGPT assisted with initial Flutter/FastAPI code, documentation and automated test preparation. I reviewed and adapted the implementation, performed the reported device tests and am responsible for the submitted explanation and final work.”

Use this only if accurate after you have actually performed those activities. Follow ESOFT's exact acknowledgement rules. The final report should explain your own decisions, observations, contributions and limitations.
