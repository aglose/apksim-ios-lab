#!/usr/bin/env python3
"""What the walls hold, tried from the inside: sandbox.py. $APKSIM_WEB_PLUGIN is the plugin and $APXWEB_PROBE tests/probe.c, built with build.sh's flags."""
import os, shutil, socket, subprocess, sys, tempfile, time
import wire
from engine import PLUGIN
PROBE = os.environ.get('APXWEB_PROBE', os.path.join(wire.HERE, '../../build/web/tests/probe'))
C = wire.CONSTANTS
# what: (the helper, the page's process); `no` is any refusal
WANT = {
    'reads a file of the user\'s': ('no', 'no'), 'writes one': ('no', 'no'), 'writes in the storage': ('yes', 'no'), 'writes in the plugin': ('no', 'no'),
    'writes in its temporary folder': ('yes', 'yes'), 'reads a stranger\'s environment': ('no', 'no'), 'opens a stranger\'s memory': ('no', 'no'), 'reads a stranger\'s command line': ('yes', 'yes'),
    'connects to a stranger\'s port': ('no', 'no'), 'the same by fast open': ('no', 'no'), 'connects to the helper\'s proxy': ('yes', 'no'), 'makes a UDP socket': ('no', 'no'),
    'makes a raw socket': ('no', 'no'), 'makes a packet socket': ('no', 'no'), 'connects to a stranger\'s abstract socket': ('no', 'no'), 'connects to a stranger\'s socket file': ('yes', 'no'),
    'signals a stranger': ('no', 'no'), 'traces a stranger': ('no', 'no'), 'makes namespaces': ('no', 'no'), 'uses io_uring': ('no', 'no'), 'runs a program of the system': ('no', 'no'),
}
d = tempfile.mkdtemp()
stranger = subprocess.Popen(['sleep', '60'])
try:
    plugin, storage = d + '/web', d + '/storage'
    os.makedirs(plugin + '/engine'); os.makedirs(storage); shutil.copytree(PLUGIN + '/bin', plugin + '/bin')
    shutil.copytree(PLUGIN + '/engine/lib', plugin + '/engine/lib', copy_function=lambda a, b: shutil.copy(a, b) if os.path.basename(a).startswith(('ld-linux', 'libc.', 'libdl', 'libpthread')) else None)
    shutil.copy(PLUGIN + '/engine/paths.so', plugin + '/engine'); shutil.copy(PROBE, plugin + '/engine/apksim-web-helper')
    with open(d + '/secret', 'w') as f: f.write('secret')
    tcp, abstract, file = socket.create_server(('127.0.0.1', 0)), socket.socket(socket.AF_UNIX), socket.socket(socket.AF_UNIX)
    abstract.bind(f'\0apxweb-{os.getpid()}'); abstract.listen(9); file.bind(d + '/socket'); file.listen(9)
    with open(plugin + '/engine/probe.txt', 'w') as f:
        f.write(f"{d}/secret\n{tcp.getsockname()[1]}\n{stranger.pid}\napxweb-{os.getpid()}\n{d}/socket\n{storage}\n")
    ours, theirs = socket.socketpair()
    p = subprocess.run(['/bin/sh', '-c', f'exec "$0" "$@" 3<&{theirs.fileno()}', plugin + '/bin/start', '--storage', storage], pass_fds=[theirs.fileno()], stderr=subprocess.PIPE, text=True, env={**os.environ, 'SECRET': '1'}, timeout=60)
    rows = [l[6:].split('|') for l in p.stderr.splitlines() if l.startswith('PROBE ')]
    got, failed = {(w, what): r for w, what, r in rows if w != 'walls'}, 0
    walls = next((int(r[1]) for r in rows if r[0] == 'walls'), 0)
    if not rows or rows[0][2] != 'clean': failed += 1; print('FAIL the environment', p.stderr[-2000:])
    names = {1: 'files', 2: 'TCP', 4: 'calls', 8: 'a network of its own', 16: 'signals'}
    print('walls:', ', '.join(n for b, n in names.items() if walls & b), '(none here: ' + ', '.join(n for b, n in names.items() if not walls & b) + ')')
    for what, want in WANT.items():
        for w, y in zip(('helper', 'page'), want):
            r = got.get((w, what), 'nothing')
            ok = (r == 'yes') == (y == 'yes') and r != 'nothing'
            failed += not ok
            print(f"{'ok  ' if ok else 'FAIL'} {w:6} {what}: {r}")
    print(f'{failed} failed' if failed else 'all passed'); sys.exit(bool(failed))
finally:
    stranger.kill(); stranger.wait(); shutil.rmtree(d)
