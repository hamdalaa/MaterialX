"""Install the recovery commands. Only --watch enables the login watcher."""
import argparse
import os
import plistlib
import shlex
import shutil
import subprocess
from pathlib import Path
from recovery import BASE, HOME

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--watch', action='store_true')
args = parser.parse_args()
BASE.mkdir(parents=True, exist_ok=True, mode=0o700)
program = BASE/'recovery.py'
shutil.copyfile(Path(__file__).with_name('recovery.py'), program)
program.chmod(0o700)
controls = HOME/'Applications/Pixel Flight Deck Controls'
controls.mkdir(parents=True, exist_ok=True)
for title, verb in [('Fast Start', 'fast'), ('Identity', 'id'), ('Recovery Status', 'status'),
                    ('Checkpoint and Restart', 'restart')]:
    launcher = controls/(title + '.command')
    launcher.write_text('#!/bin/zsh\nset -eu\n/usr/bin/python3 -I ' + shlex.quote(str(program)) +
                        ' ' + verb + '\n' + ('/usr/bin/open "$HOME/Applications/Avo.app"\n' if verb == 'fast' else ''))
    launcher.chmod(0o700)

if args.watch:
    label = 'local.avo.recovery'
    domain = f'gui/{os.getuid()}'
    agent = HOME/'Library/LaunchAgents'/(label + '.plist')
    agent.parent.mkdir(parents=True, exist_ok=True)
    if agent.exists():
        subprocess.run(['launchctl', 'bootout', domain + '/' + label], capture_output=True)
    with agent.open('wb') as f:
        plistlib.dump(dict(Label=label, ProgramArguments=['/usr/bin/python3', '-I', str(program), 'watch'],
                      RunAtLoad=True, KeepAlive=dict(SuccessfulExit=False), ProcessType='Background',
                      ThrottleInterval=60, StandardErrorPath=str(BASE/'errors.log')), f)
    agent.chmod(0o600)
    subprocess.run(['launchctl', 'bootstrap', domain, str(agent)], check=True)
