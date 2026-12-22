"""drive.py — run macopt in a pseudo-terminal and type into it like a person.

usage: python3 tests/drive.py <log> <cols> <lang> < steps

Steps, one per line:
  key <text>     wait until the screen is still, then type <text> and Enter
                 ("key" alone presses Enter)
  expect <re>    wait until the output since the last key matches <re>
                 (colours stripped); fails after the timeout
  sleep <sec>    wait that long
  wait <path>    keep reading until <path> exists (another shell is done
                 looking); fails after the timeout
  timeout <sec>  timeout for the next waits (default 120)
  home           press 0 until the main menu shows (at most 6 times)
  run <command>  wait until the screen is still, then run a shell command
                 (e.g. change a file between a scan and the answer to it)
  resize <cols>  give the terminal another width, as a person dragging the
                 window would (the screen gets SIGWINCH)
  intr           press Ctrl-C (the terminal sends SIGINT to macopt)
  exitcode <n>   macopt is expected to exit with <n>, not 0 (e.g. 130 after
                 Ctrl-C)

DRIVE_BIN runs another macopt than ./bin/macopt (an installed copy).
The raw session goes to <log>. Exit status: 0 when every step passed and
macopt exited 0 (or the exitcode step's status); 2 on a timeout; 3 when
macopt exited with another status.
"""
import os
import pty
import re
import select
import signal
import subprocess
import struct
import sys
import time
import fcntl
import termios

SGR = re.compile(rb'\x1b\[[0-9;?]*[A-Za-z]')
QUIET = 0.3          # seconds without output that count as "waiting for input"
# An alternation, not a [class]: in bytes a class would match the lead byte
# that every box-drawing character shares.
PROMPT = re.compile('❯|↵'.encode())
# The main menu: its last group line, "9  ● <name>" (item lines have no dot).
MAIN = re.compile(' 9  ● '.encode())

log_path, cols, lang = sys.argv[1], int(sys.argv[2]), sys.argv[3]
steps = [l.rstrip('\n') for l in sys.stdin if l.strip() and not l.startswith('#')]

pid, fd = pty.fork()
if pid == 0:
    os.environ['TERM'] = 'xterm-256color'
    os.environ.pop('COLUMNS', None)
    os.environ.pop('LINES', None)
    # Started from a background job, SIGINT would be ignored here and in
    # macopt: Ctrl-C (the intr step) must reach it as at a terminal.
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    # Python ignores SIGPIPE, and so would macopt: bash then prints "write
    # error: Broken pipe" when a reader leaves first, which it does not when
    # macopt is started at a terminal.
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    # DRIVE_BIN: another macopt (an installed app); DRIVE_ARGS: more options
    # for it (e.g. --restore-all).
    exe = os.environ.get('DRIVE_BIN', './bin/macopt')
    os.execv(exe, [exe, '--lang', lang] + os.environ.get('DRIVE_ARGS', '').split())
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 100, cols, 0, 0))

log = open(log_path, 'wb')
since = b''          # output since the last key
last = time.time()   # when output last arrived
alive = True
limit = 120.0
want_code = 0


def pump(t):
    """Read for up to t seconds."""
    global since, last, alive
    end = time.time() + t
    while alive and time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.01)
        if not r:
            continue
        try:
            b = os.read(fd, 65536)
        except OSError:
            alive = False
            return
        if not b:
            alive = False
            return
        log.write(b)
        since += b
        last = time.time()


def tree():
    """macopt's processes (it and what it started), as ps shows them: on a
    timeout, what it was waiting for. Read before the kill, which leaves
    the children to launchd."""
    try:
        out = subprocess.run(['ps', '-axo', 'pid=,ppid=,etime=,command='],
                             capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.SubprocessError):
        return ''
    rows = [l.split(None, 3) for l in out.splitlines() if l.strip()]
    mine, grew = {str(pid)}, True
    while grew:
        grew = False
        for r in rows:
            if len(r) > 1 and r[1] in mine and r[0] not in mine:
                mine.add(r[0])
                grew = True
    return '\n'.join(' '.join(r)[:200] for r in rows if r[0] in mine)


def fail(code, why):
    if code == 2:
        ps = tree()
        if ps:
            why += '; still running:\n' + ps
    log.write(('\n<<drive: %s>>\n' % why).encode())
    log.close()
    sys.stderr.write('drive: %s\n' % why)
    try:
        os.kill(pid, 9)
    except OSError:
        pass
    sys.exit(code)


def quiet():
    """Wait until macopt asks for input: the output has stopped and ends
    near a prompt (❯, or ↵ for "press Enter"). A screen that is still
    measuring something can be silent for a long time without a prompt."""
    end = time.time() + limit
    while time.time() < end:
        # Looked at often: each key waits for the end of QUIET, some 290
        # times in a walk, and a coarse look adds up to its step to each.
        pump(0.02)
        if not alive:
            return
        if since and time.time() - last >= QUIET:
            tail = SGR.sub(b'', since)[-600:]
            if PROMPT.search(tail):
                return
    fail(2, 'no prompt within %ds' % limit)


for step in steps:
    cmd, _, arg = step.partition(' ')
    if cmd == 'key':
        quiet()
        if not alive:
            fail(3, 'macopt ended before "%s"' % step)
        since = b''
        log.write(b'<<key %s>>' % arg.encode())
        os.write(fd, arg.encode() + b'\r')
    elif cmd == 'expect':
        rx = re.compile(arg.encode())
        end = time.time() + limit
        while not rx.search(SGR.sub(b'', since)):
            if time.time() > end or not alive:
                fail(2, 'no match for /%s/' % arg)
            pump(0.1)
    elif cmd == 'wait':
        end = time.time() + limit
        while not os.path.exists(arg):
            if not alive:
                fail(3, 'macopt ended before "%s"' % step)
            if time.time() > end:
                fail(2, 'no %s within %ds' % (arg, limit))
            pump(0.2)
    elif cmd == 'home':
        for _ in range(6):
            quiet()
            if not alive:
                fail(3, 'macopt ended before "home"')
            if MAIN.search(SGR.sub(b'', since)):
                break
            since = b''
            log.write(b'<<key 0>>')
            os.write(fd, b'0\r')
        else:
            fail(2, 'never got back to the main menu')
    elif cmd == 'run':
        quiet()
        subprocess.run(arg, shell=True, check=False)
    elif cmd == 'sleep':
        pump(float(arg))
    elif cmd == 'resize':
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 100, int(arg), 0, 0))
        try:
            os.kill(pid, signal.SIGWINCH)
        except OSError:
            pass
    elif cmd == 'intr':
        log.write(b'<<ctrl-c>>')
        os.write(fd, b'\x03')
    elif cmd == 'exitcode':
        want_code = int(arg)
    elif cmd == 'timeout':
        limit = float(arg)
    else:
        fail(2, 'unknown step "%s"' % step)

end = time.time() + 30
while alive and time.time() < end:
    pump(0.2)
if alive:
    fail(3, 'macopt did not exit')
_, status = os.waitpid(pid, 0)
log.close()
code = os.WEXITSTATUS(status) if os.WIFEXITED(status) else 128
if code != want_code:
    sys.stderr.write('drive: macopt exited %d\n' % code)
    sys.exit(3)
