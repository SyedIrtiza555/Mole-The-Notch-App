# python tool/live_check.py plain|planner|settings|notes 0 [config json]
# Refuses to run beside a running Notch: only one may run.
# Runs the release build on throwaway data with every input hook off, and reads
# only this process's own windows and counters. No capture, no input.
import ctypes as C, ctypes.wintypes as W, json, os, subprocess, sys, tempfile, time, shutil
exe = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', 'build', 'windows', 'x64', 'runner', 'Release', 'notch_app.exe'))
d = tempfile.mkdtemp(prefix='notchlive'); env = dict(os.environ, NOTCH_DATA_DIR=d)
EXTRA = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
json.dump({'tuning': {k: False for k in ('gestures', 'chords', 'edges', 'corners', 'capsLayer')}, 'disabledModules': ['clipboard'], 'setupDone': True, **EXTRA}, open(d + '/config.json', 'w'))
json.dump({'v': 1, 'groups': ['Notes'], 'notes': [{'id': str(i), 'text': 'Test %d\nbody' % i, 'group': 'Notes', 'color': i % 6, 'x': 60 + i * 30, 'y': 120 + i * 30, 'w': 200, 'h': 140, 'top': i == 0, 'folded': i == 1} for i in range(int(sys.argv[2]))]}, open(d + '/notes.json', 'w'))
u = C.WinDLL('user32'); k = C.WinDLL('kernel32'); ps = C.WinDLL('psapi')
u.SetProcessDpiAwarenessContext(C.c_void_p(-4))
class PMC(C.Structure): _fields_ = [('cb', W.DWORD), ('f', W.DWORD)] + [(n, C.c_size_t) for n in 'pws ws qpp qp qnp qn pf ppf pu'.split()]
k.OpenProcess.restype = W.HANDLE
def run(args, secs):
    p = subprocess.Popen([exe] + args, env=env); time.sleep(secs)
    if p.poll() is not None: print('exited', p.returncode); return
    wins = []
    @C.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
    def cb(h, _):
        pid = W.DWORD(); u.GetWindowThreadProcessId(W.HWND(h), C.byref(pid))
        if pid.value == p.pid and u.IsWindowVisible(W.HWND(h)):
            n = C.create_unicode_buffer(99); t = C.create_unicode_buffer(99); r = W.RECT()
            u.GetClassNameW(W.HWND(h), n, 99); u.GetWindowTextW(W.HWND(h), t, 99); u.GetWindowRect(W.HWND(h), C.byref(r))
            wins.append((h, n.value, t.value, (r.left, r.top, r.right - r.left, r.bottom - r.top), bool(u.GetWindowLongW(W.HWND(h), -20) & 8)))
        return True
    u.EnumWindows(cb, 0)
    for w in wins: print(w[1:])
    H = k.OpenProcess(0x1F0FFF, False, p.pid)
    def cpu():
        a = [W.FILETIME() for _ in range(4)]; k.GetProcessTimes(W.HANDLE(H), *[C.byref(x) for x in a])
        return sum((x.dwHighDateTime << 32 | x.dwLowDateTime) for x in a[2:]) / 1e7
    c = cpu(); time.sleep(8); c = cpu() - c
    m = PMC(); m.cb = C.sizeof(m); ps.GetProcessMemoryInfo(W.HANDLE(H), C.byref(m), m.cb)
    print('cpu %.3f%% of one core, working set %.1f MB, private %.1f MB' % (c / 8 * 100, m.ws / 2**20, m.pf / 2**20))
    tool = [w for w in wins if w[2] in ('Notes', 'Notes editor', 'Teleprompter', 'Planner', 'Notch settings', 'Welcome to Notch')]
    if tool:
        u.PostMessageW(W.HWND(tool[0][0]), 0x10, 0, 0); time.sleep(4)
        ps.GetProcessMemoryInfo(W.HANDLE(H), C.byref(m), m.cb)
        print('after closing %s: alive' % tool[0][2], p.poll() is None, 'window gone', not u.IsWindow(W.HWND(tool[0][0])), 'working set %.1f private %.1f' % (m.ws / 2**20, m.pf / 2**20))
    main = [w for w in wins if w[2] == 'Notch']
    u.PostMessageW(W.HWND(main[0][0]), 0x10, 0, 0)
    try: print('exit', p.wait(8))
    except Exception: print('DID NOT EXIT'); p.kill()
run([] if sys.argv[1] == 'plain' else ['--' + sys.argv[1]], 15)
# A NOTCH_TRACE build records its own errors and slow frames; report them.
for f in sorted(os.listdir(os.path.join(d, 'sessions'))) if os.path.isdir(os.path.join(d, 'sessions')) else []:
    ev = [json.loads(l) for l in open(os.path.join(d, 'sessions', f), encoding='utf-8') if l.strip()]
    errs = [e for e in ev if e['k'] == 'error']
    slow = [e['ms'] for e in ev if e['k'] == 'slow']
    print('trace: %d errors, %d slow frames (worst %s ms)' % (len(errs), len(slow), max(slow) if slow else 0))
    for e in errs[:10]: print('  ERROR [%s] %s' % (e.get('w'), e['m'].splitlines()[0][:160]))
shutil.rmtree(d, ignore_errors=True)
