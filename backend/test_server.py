import tempfile
import unittest
import uuid
from pathlib import Path
from fastapi.testclient import TestClient
from server import create_app


def uid(): return str(uuid.uuid4())


class ApiTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.path = Path(self.temp.name)/'test.db'
        self.app = create_app(self.path, 'test-token')
        self.client = TestClient(self.app)
        self.headers = {'Authorization': 'Bearer test-token'}
        self.subject = dict(title='Mobile Development', color='blue', goal=240)

    def tearDown(self):
        self.client.close()
        self.temp.cleanup()

    def create(self, kind='subject', data=None, entry_id=None, key=None):
        return self.client.post('/v1/entries', json=dict(id=entry_id or uid(), kind=kind, data=data or self.subject),
                                headers={**self.headers, 'Idempotency-Key': key or uid()})

    def write_headers(self, version):
        return {**self.headers, 'If-Match': str(version), 'Idempotency-Key': uid()}

    def test_full_crud_and_persistence(self):
        r = self.create();self.assertEqual(r.status_code, 201);item=r.json()
        self.assertEqual(self.client.get('/v1/entries/'+item['id'],headers=self.headers).json()['data'],self.subject)
        changed={**self.subject,'goal':300}
        r=self.client.put('/v1/entries/'+item['id'],json={'kind':'subject','data':changed},headers=self.write_headers(1))
        self.assertEqual(r.json()['version'],2)
        other=TestClient(create_app(self.path,'test-token'))
        self.assertEqual(other.get('/v1/entries',headers=self.headers).json()['entries'][0]['data']['goal'],300)
        other.close()
        r=self.client.delete('/v1/entries/'+item['id'],headers=self.write_headers(2));self.assertTrue(r.json()['deleted'])
        self.assertEqual(self.client.get('/v1/entries',headers=self.headers).json()['entries'],[])

    def test_authentication(self):
        self.assertEqual(self.client.get('/v1/changes').status_code,401)
        self.assertEqual(self.client.get('/v1/changes',headers={'Authorization':'Bearer wrong'}).status_code,401)
        self.assertEqual(self.client.get('/health').status_code,200)

    def test_validation(self):
        for data in [{**self.subject,'goal':-1},{**self.subject,'title':''},{**self.subject,'goal':True},{**self.subject,'extra':3}]:
            self.assertEqual(self.create(data=data).status_code,422)
        self.assertEqual(self.create(kind='unknown').status_code,422)

    def test_all_entry_kinds(self):
        cases=[('task',dict(title='CW2',subjectId='',due='2026-12-05',priority='high',done=False,notes='')),
               ('card',dict(question='What is MVVM?',answer='A separation of view, model and view model.',subjectId='',due='2026-12-05',reviews=0)),
               ('session',dict(title='Revision',subjectId='',date='2026-12-05',minutes=25,notes='')),
               ('plan',dict(title='Review',subjectId='',date='2026-12-05',time='17:30',minutes=45))]
        for kind,data in cases:self.assertEqual(self.create(kind,data).status_code,201)

    def test_conflict_does_not_overwrite(self):
        item=self.create().json();url='/v1/entries/'+item['id']
        first={**self.subject,'goal':360}
        self.client.put(url,json={'kind':'subject','data':first},headers=self.write_headers(1))
        stale=self.client.put(url,json={'kind':'subject','data':self.subject},headers=self.write_headers(1))
        self.assertEqual(stale.status_code,409);self.assertEqual(stale.json()['current']['version'],2)
        self.assertEqual(self.client.get(url,headers=self.headers).json()['data']['goal'],360)

    def test_timeout_retry_is_idempotent(self):
        entry_id,key=uid(),uid()
        first=self.create(entry_id=entry_id,key=key);second=self.create(entry_id=entry_id,key=key)
        self.assertEqual(first.json(),second.json())
        self.assertEqual(self.client.get('/v1/changes',headers=self.headers).json()['cursor'],1)
        self.assertEqual(self.create(data={**self.subject,'goal':10},entry_id=entry_id,key=key).status_code,409)

    def test_delete_tombstone_and_incremental_cursor(self):
        item=self.create().json();cursor=item['seq']
        self.client.delete('/v1/entries/'+item['id'],headers=self.write_headers(1))
        pull=self.client.get('/v1/changes',params={'since':cursor},headers=self.headers).json()
        self.assertEqual(len(pull['entries']),1);self.assertTrue(pull['entries'][0]['deleted'])
        again=self.client.get('/v1/changes',params={'since':pull['cursor']},headers=self.headers).json()
        self.assertEqual(again['entries'],[])

    def test_restore_deleted_entry_requires_current_version(self):
        item=self.create().json();url='/v1/entries/'+item['id']
        self.client.delete(url,headers=self.write_headers(1))
        r=self.client.put(url,json={'kind':'subject','data':self.subject},headers=self.write_headers(2))
        self.assertEqual(r.status_code,200);self.assertFalse(r.json()['deleted'])

    def test_precondition_and_cursor_validation(self):
        item=self.create().json()
        self.assertEqual(self.client.delete('/v1/entries/'+item['id'],headers=self.headers).status_code,428)
        self.assertEqual(self.client.get('/v1/changes?since=-1',headers=self.headers).status_code,422)
        self.assertEqual(self.client.get('/v1/changes?since=999',headers=self.headers).status_code,409)

    def test_dataset_identity_survives_restart(self):
        a=self.client.get('/v1/changes',headers=self.headers).json()['datasetId']
        other=TestClient(create_app(self.path,'test-token'))
        self.assertEqual(other.get('/v1/changes',headers=self.headers).json()['datasetId'],a)
        other.close()

if __name__=='__main__': unittest.main(verbosity=2)
