#!/usr/bin/python3
"""Single-user Avo recovery service. No raw disk access or automatic restore."""
import datetime as dt
import fcntl
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import time
import uuid

HOME = Path.home()
BASE = HOME/'Library/Application Support/Avo Control'
CTL = HOME/'Applications/Avo.app/Contents/MacOS/avoctl'
LIMIT = {'daily':7, 'close':5, 'failure':3}
ACTIVE = ('running','suspended')
os.umask(0o077)

def run(*args):
    p = subprocess.run([str(CTL),*args], text=True, capture_output=True, timeout=150)
    if p.returncode:
        raise RuntimeError(p.stderr.strip()[:240] or 'Emulator command failed')
    return json.loads(p.stdout) if p.stdout.strip() else {}

def save(path, obj):
    tmp = path.with_suffix('.tmp')
    with tmp.open('w') as f:
        json.dump(obj,f,indent=2)
        f.flush()
        os.fsync(f.fileno())
    tmp.replace(path)

def identity():
    storage = run('storage')
    key = str(uuid.UUID(storage['data']['id']))
    return {'id':key,'name':'Pixel-'+key[:8], 'android':storage['data']['android']}, storage['volume']['freeBytes']

def detect(old,new):
    before,after = old.get('state'),new['state']
    if not old:return None
    if after=='failed' and before!='failed':return 'failure'
    if before in ACTIVE and after=='stopped':return 'failure' if new.get('detail') else 'close'
    if before in ACTIVE and after in ACTIVE:
        if old.get('bootedAt') and new.get('bootedAt') and old['bootedAt']!=new['bootedAt']:return 'failure'
        if old.get('openDisplays',0)>new.get('openDisplays',0):return 'close'
    return None

def snapshot(data,kind,ident,free,path):
    now=dt.datetime.now().astimezone()
    items=data.setdefault('managed',[])
    existing={p['id']:p for p in run('checkpoints')['checkpoints']}
    items[:]=[m for m in items if m['id'] in existing and existing[m['id']].get('reason')=='manual' and existing[m['id']].get('detail')==m['name']]
    if kind=='daily' and any(m['kind']==kind and m['day']==now.date().isoformat() for m in items):
        return 'Already verified today'
    if free<8*1024**3:raise RuntimeError('Less than 8 GiB free. Checkpoint deferred')
    label=ident['name']+' '+kind+' '+now.strftime('%Y%m%d-%H%M%S')
    checkpoint=run('checkpoints','create',label)
    cid=checkpoint['id']
    if cid in existing or not any(p['id']==cid and p.get('detail')==label for p in run('checkpoints')['checkpoints']):
        raise RuntimeError('New checkpoint could not be verified')
    items.append(dict(id=cid,name=label,kind=kind,day=now.date().isoformat()))
    save(path,data)
    for m in [m for m in items if m['kind']==kind][:-LIMIT[kind]]:
        run('checkpoints','delete',m['id'])
        items.remove(m)
        save(path,data)
    return checkpoint

def task(action):
    BASE.mkdir(mode=0o700,parents=True,exist_ok=True)
    with (BASE/'lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        status=run('status')
        ident,free=identity()
        path=BASE/(ident['id']+'.json')
        data=json.loads(path.read_text()) if path.exists() else {'identity':ident}
        old=data.get('previous',{})
        cur={k:status[k] for k in ('state','openDisplays','bootedAt') if k in status}
        if action=='status':return {**data,'live':cur}
        if action=='id':return ident
        if action=='daily':return snapshot(data,'daily',ident,free,path)
        if action=='fast':
            if status['state']!='running':run('start')
            return run('status')
        if action=='restart':
            snapshot(data,'close',ident,free,path)
            run('restart')
            return run('status')
        if action!='observe':raise ValueError('Use status, fast, restart, daily or id')
        event=detect(old,status)
        if status['state'] in ('starting','stopping','suspending','notInstalled'):return
        if event:
            data['pending']=event
        data['previous']=cur
        pending=data.get('pending')
        if pending:
            save(path,data)
            snapshot(data,data['pending'],ident,free,path)
            data.pop('pending')
        if cur!=old or pending or not path.exists():
            save(path,data)

def watch():
    BASE.mkdir(mode=0o700,parents=True,exist_ok=True)
    domain=subprocess.check_output(['/bin/launchctl','print',f'gui/{os.getuid()}'],text=True,errors='replace')
    boot=subprocess.check_output(['/usr/sbin/sysctl','-n','kern.boottime'],text=True)
    session=boot.strip()+' '+re.search(r'asid = (\d+)',domain).group(1)
    marker=BASE/'login-session'
    if not marker.exists() or marker.read_text()!=session:
        if run('status')['state']=='stopped':task('fast')
        marker.write_text(session)
    while True:
        try:
            if subprocess.call(['/usr/bin/pgrep','-x','AvoDaemon'],stdout=subprocess.DEVNULL)==0:
                task('observe')
            time.sleep(10)
        except Exception as exc:
            print(dt.datetime.now(),str(exc)[:240],file=sys.stderr,flush=True)
            time.sleep(60)

if __name__=='__main__':
    action=sys.argv[1] if len(sys.argv)>1 else 'status'
    if action=='watch':watch()
    else:print(json.dumps(task(action),indent=2))
