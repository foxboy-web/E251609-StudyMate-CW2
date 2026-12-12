"""StudyMate single-learner REST API. Run: python server.py"""
from __future__ import annotations
import argparse
import hashlib
import hmac
import json
import os
import sqlite3
import threading
import uuid
from datetime import date, datetime
from contextlib import contextmanager
from pathlib import Path
from typing import Any
from fastapi import FastAPI, HTTPException, Request, Depends, Header
from fastapi.responses import JSONResponse
from fastapi.security import HTTPBearer
from pydantic import BaseModel, ConfigDict

KINDS = {'subject', 'task', 'card', 'session', 'plan'}


def validate(kind: str, data: dict) -> dict:
    if kind not in KINDS:
        raise HTTPException(422, 'Unknown entry kind')
    schemas = {
        'subject': {'title', 'color', 'goal'},
        'task': {'title', 'subjectId', 'due', 'priority', 'done', 'notes'},
        'card': {'question', 'answer', 'subjectId', 'due', 'reviews'},
        'session': {'title', 'subjectId', 'date', 'minutes', 'notes'},
        'plan': {'title', 'subjectId', 'date', 'time', 'minutes'},
    }
    if set(data) != schemas[kind]:
        raise HTTPException(422, 'Incorrect fields for this entry kind')
    for key in ['title', 'question', 'answer']:
        if key in data and (not isinstance(data[key], str) or not data[key].strip() or len(data[key]) > (2000 if key == 'answer' else 200)):
            raise HTTPException(422, f'Invalid {key}')
    if 'notes' in data and (not isinstance(data['notes'], str) or len(data['notes']) > 2000):
        raise HTTPException(422, 'Notes must contain at most 2000 characters')
    for key in ['due', 'date']:
        if key in data:
            try:
                value = date.fromisoformat(data[key])
                if value.isoformat() != data[key] or not 2000 <= value.year <= 2100:
                    raise ValueError()
            except (ValueError, TypeError):
                raise HTTPException(422, f'{key} must be YYYY-MM-DD between 2000 and 2100')
    if 'subjectId' in data and data['subjectId'] != '':
        try:
            uuid.UUID(data['subjectId'])
        except (ValueError, TypeError, AttributeError):
            raise HTTPException(422, 'Invalid subject ID')
    for key, lower, upper in [('goal', 1, 10080), ('minutes', 1, 1440), ('reviews', 0, 1000000)]:
        if key in data and (type(data[key]) is not int or not lower <= data[key] <= upper):
            raise HTTPException(422, f'Invalid {key}')
    if kind == 'subject' and data['color'] not in ['blue', 'green', 'orange', 'purple', 'rose']:
        raise HTTPException(422, 'Invalid subject colour')
    if kind == 'task' and (data['priority'] not in ['high', 'medium', 'low'] or type(data['done']) is not bool):
        raise HTTPException(422, 'Invalid priority or done state')
    if kind == 'plan':
        try:
            datetime.strptime(data['time'], '%H:%M')
            if len(data['time']) != 5:
                raise ValueError()
        except (ValueError, TypeError):
            raise HTTPException(422, 'Time must be HH:MM')
    return data


class EntryBody(BaseModel):
    model_config = ConfigDict(extra='forbid')
    kind: str
    data: dict[str, Any]


class CreateBody(EntryBody):
    id: str


class Store:
    def __init__(self, path):
        self.path = str(path)
        self.lock = threading.RLock()
        Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        with self.connect() as db:
            db.executescript('''
            PRAGMA journal_mode=WAL;
            CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS entries(id TEXT PRIMARY KEY, kind TEXT NOT NULL,
              data TEXT NOT NULL, version INTEGER NOT NULL, deleted INTEGER NOT NULL,
              seq INTEGER NOT NULL UNIQUE);
            CREATE TABLE IF NOT EXISTS mutations(id TEXT PRIMARY KEY, fingerprint TEXT NOT NULL,
              response TEXT NOT NULL, status INTEGER NOT NULL);
            ''')
            db.execute('INSERT OR IGNORE INTO meta VALUES (?,?)', ('dataset_id', str(uuid.uuid4())))
            db.execute('INSERT OR IGNORE INTO meta VALUES (?,?)', ('seq', '0'))

    @contextmanager
    def connect(self):
        db = sqlite3.connect(self.path, timeout=10)
        db.row_factory = sqlite3.Row
        try:
            yield db
            db.commit()
        except Exception:
            db.rollback()
            raise
        finally:
            db.close()

    @staticmethod
    def entry(row):
        return dict(id=row['id'], kind=row['kind'], data=json.loads(row['data']),
                    version=row['version'], deleted=bool(row['deleted']), seq=row['seq'])

    def changes(self, since):
        with self.lock, self.connect() as db:
            cursor = int(db.execute("SELECT value FROM meta WHERE key='seq'").fetchone()[0])
            dataset = db.execute("SELECT value FROM meta WHERE key='dataset_id'").fetchone()[0]
            if since > cursor:
                raise HTTPException(409, 'Cursor is newer than this database')
            rows = db.execute('SELECT * FROM entries WHERE seq>? AND seq<=? ORDER BY seq', (since, cursor)).fetchall()
            return dict(datasetId=dataset, cursor=cursor, entries=[self.entry(r) for r in rows])

    def mutate(self, method, entry_id, body, base, mutation_id):
        try:
            uuid.UUID(entry_id)
            uuid.UUID(mutation_id)
        except (ValueError, TypeError, AttributeError):
            raise HTTPException(422, 'Entry and Idempotency-Key must be UUIDs')
        fingerprint = hashlib.sha256(json.dumps([method, entry_id, body, base], sort_keys=True).encode()).hexdigest()
        with self.lock, self.connect() as db:
            db.execute('BEGIN IMMEDIATE')
            cached = db.execute('SELECT * FROM mutations WHERE id=?', (mutation_id,)).fetchone()
            if cached:
                if cached['fingerprint'] != fingerprint:
                    raise HTTPException(409, 'Idempotency-Key reused for a different request')
                return JSONResponse(json.loads(cached['response']), cached['status'])
            row = db.execute('SELECT * FROM entries WHERE id=?', (entry_id,)).fetchone()
            if method == 'POST':
                if row:
                    return JSONResponse(dict(error='conflict', current=self.entry(row)), 409)
                version = 1
                kind, data, deleted = body['kind'], validate(body['kind'], body['data']), False
            else:
                if row is None:
                    raise HTTPException(404, 'Entry not found')
                if base != row['version']:
                    return JSONResponse(dict(error='conflict', current=self.entry(row)), 409)
                version, kind = row['version'] + 1, row['kind']
                if method == 'PUT':
                    if body['kind'] != kind:
                        raise HTTPException(422, 'Entry kind cannot be changed')
                    data, deleted = validate(kind, body['data']), False
                else:
                    data, deleted = json.loads(row['data']), True
            seq = int(db.execute("SELECT value FROM meta WHERE key='seq'").fetchone()[0]) + 1
            result = dict(id=entry_id, kind=kind, data=data, version=version, deleted=deleted, seq=seq)
            db.execute('INSERT OR REPLACE INTO entries VALUES (?,?,?,?,?,?)',
                       (entry_id, kind, json.dumps(data), version, int(deleted), seq))
            db.execute("UPDATE meta SET value=? WHERE key='seq'", (str(seq),))
            status = 201 if method == 'POST' else 200
            db.execute('INSERT INTO mutations VALUES (?,?,?,?)', (mutation_id, fingerprint, json.dumps(result), status))
            return JSONResponse(result, status)


def create_app(db_path=None, token=None):
    store = Store(db_path or os.environ.get('STUDYMATE_DB', str(Path(__file__).parent/'data/studymate.db')))
    expected = token or os.environ.get('STUDYMATE_TOKEN', 'studymate-local-demo')
    api = FastAPI(title='StudyMate REST API', version='1.0.0', docs_url='/docs')
    api.state.store = store

    bearer = HTTPBearer(auto_error=False)

    def auth(request: Request, credentials=Depends(bearer)):
        supplied = request.headers.get('authorization', '')
        if not hmac.compare_digest(supplied, 'Bearer ' + expected):
            raise HTTPException(401, 'A valid bearer token is required')

    def version(request):
        try:
            v = int(request.headers.get('if-match', '').strip('"'))
            if v < 0:
                raise ValueError()
            return v
        except ValueError:
            raise HTTPException(428, 'If-Match must contain the last known integer version')

    @api.middleware('http')
    async def bounded_body(request: Request, call_next):
        if request.method in {'POST', 'PUT'}:
            try:
                if int(request.headers.get('content-length', '0')) > 32768:
                    return JSONResponse({'detail': 'Request too large'}, 413)
            except ValueError:
                return JSONResponse({'detail': 'Invalid content length'}, 400)
        return await call_next(request)

    @api.get('/health')
    def health():
        return {'status': 'ok', 'service': 'StudyMate'}

    @api.get('/v1/changes', dependencies=[Depends(auth)])
    def changes(since: int = 0):
        if since < 0:
            raise HTTPException(422, 'Cursor cannot be negative')
        return store.changes(since)

    @api.get('/v1/entries', dependencies=[Depends(auth)])
    def entries(kind: str | None = None):
        if kind is not None and kind not in KINDS:
            raise HTTPException(422, 'Invalid kind')
        with store.connect() as db:
            rows = db.execute('SELECT * FROM entries WHERE deleted=0 ORDER BY seq').fetchall()
            return {'entries': [store.entry(r) for r in rows if kind is None or r['kind'] == kind]}

    @api.get('/v1/entries/{entry_id}', dependencies=[Depends(auth)])
    def entry(entry_id: str):
        with store.connect() as db:
            row = db.execute('SELECT * FROM entries WHERE id=?', (entry_id,)).fetchone()
            if row is None or row['deleted']:
                raise HTTPException(404, 'Entry not found')
            return store.entry(row)

    @api.post('/v1/entries', dependencies=[Depends(auth)])
    def create(body: CreateBody, request: Request, idempotency_key: str | None = Header(default=None, description="Required UUID for this operation; reuse only when retrying the identical request")):
        return store.mutate('POST', body.id, body.model_dump(exclude={'id'}), 0, idempotency_key)

    @api.put('/v1/entries/{entry_id}', dependencies=[Depends(auth)])
    def update(entry_id: str, body: EntryBody, request: Request, idempotency_key: str | None = Header(default=None), if_match: str | None = Header(default=None, description="Required last known integer record version")):
        return store.mutate('PUT', entry_id, body.model_dump(), version(request), idempotency_key)

    @api.delete('/v1/entries/{entry_id}', dependencies=[Depends(auth)])
    def delete(entry_id: str, request: Request, idempotency_key: str | None = Header(default=None), if_match: str | None = Header(default=None, description="Required last known integer record version")):
        return store.mutate('DELETE', entry_id, {}, version(request), idempotency_key)

    return api


if __name__ == '__main__':
    import uvicorn
    parser = argparse.ArgumentParser()
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--port', default=8000, type=int)
    args = parser.parse_args()
    uvicorn.run(create_app(), host=args.host, port=args.port)
