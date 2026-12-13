import unittest
from unittest.mock import patch
from pathlib import Path
import tempfile
import recovery as r

class Recovery(unittest.TestCase):
 def test_events(self):
  old=dict(state='running',openDisplays=2,bootedAt='a')
  for state,event in [('stopped','close'),('failed','failure'),('running',None),('suspended',None)]:
   self.assertEqual(r.detect(old,dict(old,state=state)),event)
  self.assertEqual(r.detect(old,dict(old,openDisplays=1)),'close')
  self.assertEqual(r.detect(old,dict(old,bootedAt='b')),'failure')
  self.assertEqual(r.detect(old,dict(old,state='stopped',detail='unexpected')),'failure')
  self.assertIsNone(r.detect({},old))

 def test_retention(self):
  records=[dict(id='user',reason='manual',detail='personal'),dict(id='other',reason='root')]
  def run(*a):
   if len(a)==1:return dict(checkpoints=records)
   if a[1]=='create':
    row=dict(id=str(r.uuid.uuid4()),reason='manual',detail=a[2])
    records.append(row)
    return row
   self.assertNotIn(a[2],['user','other'])
   records[:]=[p for p in records if p['id']!=a[2]]
  with tempfile.TemporaryDirectory() as d, patch.object(r,'run',run):
   path=Path(d)/'test.json'
   data={}
   def create(k):return r.snapshot(data,k,{'name':'test'},10**11,path)
   create('daily')
   self.assertEqual(create('daily'),'Already verified today')
   for i in range(9):create('close');create('failure')
   self.assertEqual(len(records),2+1+5+3)
   self.assertEqual(records[0]['id'],'user')
   with self.assertRaises(RuntimeError):r.snapshot(data,'failure',{},1,path)

 def test_observer_retries_and_never_restores(self):
  status={'state':'running','bootedAt':'a','openDisplays':2}
  ident={'id':'lab','name':'unit'}
  entries=[]
  fail=[True]
  def fake(*args):
   if args==('status',):return dict(status)
   if args==('checkpoints',):return {'checkpoints':entries}
   if args[:2]==('checkpoints','create'):
    if fail[0]:
     fail[0]=False
     raise RuntimeError('busy')
    e=dict(id=str(r.uuid.uuid4()),reason='manual',detail=args[2])
    entries.append(e)
    return e
   self.fail(args)
  with tempfile.TemporaryDirectory() as d, patch.object(r,'BASE',Path(d)), patch.object(r,'run',fake), patch.object(r,'identity',return_value=(ident,10**11)):
   r.task('observe')
   status.update(openDisplays=1)
   with self.assertRaises(RuntimeError):r.task('observe')
   self.assertEqual(r.task('status')['pending'],'close')
   r.task('observe')
   r.task('observe')
   status.update(state='failed')
   r.task('observe')
   r.task('observe')
   self.assertEqual([x['kind'] for x in r.task('status')['managed']],['close','failure'])
   self.assertEqual(len(entries),2)
