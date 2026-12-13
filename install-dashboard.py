import os,plistlib,subprocess,shutil,sys
from pathlib import Path
root=Path(__file__).resolve().parent
home=Path.home()
state=home/'Library/Application Support/Avo Control'
import argparse
from native.runtime import check, stage

parser = argparse.ArgumentParser(description="Install Pixel Flight Deck and its login service")
parser.add_argument('--replace', action='store_true', help='Update an existing installation')
args = parser.parse_args()
node,adb,server=check()
label='local.avo.dashboard'
domain=f'gui/{os.getuid()}'
target=home/'Library/LaunchAgents'/(label+'.plist')
app=home/'Applications/Pixel Flight Deck.app'
deployment=state/'dashboard'
controls=home/'Applications/Pixel Flight Deck Controls'
if not args.replace and any(p.exists() for p in (target,app,deployment,controls,state/'runtime',state/'recovery.py')):
    sys.exit('Existing installation found. Quit Pixel Flight Deck and run npm run setup -- --replace to update.')
subprocess.run(['bash','native/build.sh',str(app)],cwd=root,check=True)
state.mkdir(mode=0o700,parents=True,exist_ok=True)
target.parent.mkdir(parents=True,exist_ok=True)
stage(state/'runtime',node,adb,server)
subprocess.run([sys.executable,'-B',root/'install-recovery.py'],check=True)
deployment.mkdir(mode=0o700,exist_ok=True)
for name in ['dashboard.mjs','preview.mjs','live.mjs','server.mjs','device.mjs','lab.mjs','root.mjs','tools.mjs','network.mjs','inspect-apk.py','package.json','package-lock.json']:
    shutil.copyfile(root/name,deployment/name)
shutil.copytree(root/'web',deployment/'web',dirs_exist_ok=True)
subprocess.run(['npm','ci','--omit=dev','--ignore-scripts','--no-audit','--no-fund'],cwd=deployment,check=True)
(deployment/'lab').mkdir(mode=0o700,exist_ok=True)
root=deployment
if target.exists():
    subprocess.run(['launchctl','bootout',domain+'/'+label],capture_output=True)
pl=dict(Label=label,ProgramArguments=[str(node),str(root/'dashboard.mjs')],WorkingDirectory=str(root),
        RunAtLoad=True,KeepAlive=True,ThrottleInterval=5,ProcessType='Standard',
        StandardErrorPath=str(state/'dashboard.log'),
        EnvironmentVariables={'PATH':os.pathsep.join([str(state/'runtime'), str(Path(node).parent),
            str(Path(shutil.which('scrcpy')).parent),'/usr/local/bin','/usr/bin','/bin','/usr/sbin','/sbin']),
            **{k:os.environ[k] for k in ('JAVA_HOME','ANDROID_HOME') if k in os.environ}})
with target.open('wb') as f:plistlib.dump(pl,f)
target.chmod(0o600)
controls=home/'Applications/Pixel Flight Deck Controls'
controls.mkdir(parents=True,exist_ok=True)
launcher=controls/'Dashboard.command'
launcher.write_text('''#!/bin/zsh
set -eu
umask 077
cd "$HOME/Library/Application Support/Avo Control"
if ! /bin/launchctl print "gui/$(/usr/bin/id -u)/local.avo.dashboard" >/dev/null 2>&1; then
  /bin/launchctl bootstrap "gui/$(/usr/bin/id -u)" "$HOME/Library/LaunchAgents/local.avo.dashboard.plist"
fi
for n in {1..30}; do
 if /usr/bin/curl -fsS --noproxy '*' --max-time 1 http://127.0.0.1:8498/ >/dev/null 2>&1; then
   code=$(/usr/bin/openssl rand -hex 32)
   printf '%s' "$code" > dashboard.pair
   /usr/bin/open "http://127.0.0.1:8498/#pair=$code"
   exit 0
 fi
 sleep 0.5
done
echo 'Pixel Flight Deck is unavailable. Check the dashboard log.' >&2
exit 1
''')
launcher.chmod(0o700)
subprocess.run(['launchctl','bootstrap',domain,str(target)],check=True)
