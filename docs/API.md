# REST API

Run `backend/server.py`. Swagger/OpenAPI explorer: `http://127.0.0.1:8000/docs`. Base URL has no trailing `/v1`; the app appends paths itself.

Except `/health` and the documentation endpoints, send `Authorization: Bearer studymate-local-demo` (or configured token). JSON requests use `Content-Type: application/json`. Writes require a new UUID `Idempotency-Key`; retry the same operation with the same UUID. PUT/DELETE also require `If-Match: N`, where N is the version last fetched. Validation returns422, missing/invalid version428, missing/invalid mutation UUID422, missing record404, version conflict409, bad bearer token401. A reused mutation key with different content is409.

| Method | Route | Result |
| --- | --- | --- |
| GET | /health | status check (no token) |
| GET | /v1/entries?kind=task | active records, optional kind filter |
| GET | /v1/entries/{uuid} | one active record |
| POST | /v1/entries | create with client UUID |
| PUT | /v1/entries/{uuid} | replace validated payload, increment version |
| DELETE | /v1/entries/{uuid} | retain tombstone, increment version |
| GET | /v1/changes?since=0 | latest records changed since cursor, including deletes |

Create example (PowerShell: prefer `curl.exe`, not the `curl` alias):

```http
POST /v1/entries
Authorization: Bearer studymate-local-demo
Content-Type: application/json
Idempotency-Key: bf147253-41e0-41ec-955c-ac0e3b96bfd8

{"id":"a62747c2-8826-4eed-957e-23faf844cad7","kind":"subject","data":{"title":"Mobile Development","color":"blue","goal":180}}
```

Successful body:

```json
{"id":"a62747c2-8826-4eed-957e-23faf844cad7","kind":"subject","data":{"title":"Mobile Development","color":"blue","goal":180},"version":1,"deleted":false,"seq":1}
```

`seq` is server change metadata; Flutter ignores it on individual records and uses the changefeed's global cursor. The backend returns201 for create and200 for successful update/delete.

Update uses a **different mutation UUID**:

```http
PUT /v1/entries/a62747c2-8826-4eed-957e-23faf844cad7
Authorization: Bearer studymate-local-demo
Content-Type: application/json
Idempotency-Key: b7e28c12-dc6f-47db-ac39-cd3fbd4e2f71
If-Match: 1

{"kind":"subject","data":{"title":"Mobile Development","color":"blue","goal":240}}
```

If another device already updated version1, response409:

```json
{"error":"conflict","current":{"id":"a62747c2-8826-4eed-957e-23faf844cad7","kind":"subject","data":{"title":"Mobile Development","color":"blue","goal":200},"version":2,"deleted":false,"seq":2}}
```

A changefeed response contains `datasetId` (persistent backend UUID), `cursor` (global sequence), and `entries`. Store the cursor only after applying its records. It returns each changed record's latest state, not every historical edit. Delete responses and feed entries have `deleted:true`. Keeping a local edit after a remote delete can PUT against the tombstone's current version and restore it. POST cannot reuse an existing UUID.

## Inspect server data without the app

In `backend`, with the server running, use Python:

```python
import json, urllib.request
r = urllib.request.Request('http://127.0.0.1:8000/v1/entries',
    headers={'Authorization':'Bearer studymate-local-demo'})
print(json.load(urllib.request.urlopen(r)))
```

For a reproducible end-to-end example use `app/integration_host/rest_roundtrip_test.dart`: two real SQLite clients create, update, produce/resolve a conflict and delete through HTTP. Run against a new isolated test backend, not a learner's live dataset.
