#!/usr/bin/env bash
# **************************************************************************** #
#  test_a_maze_ing.sh - single-file A-Maze-ing tester                          #
#                                                                              #
#  Usage (from your project folder, the one that contains a_maze_ing.py):      #
#      bash ../test_a_maze_ing.sh                  -> test everything          #
#      bash ../test_a_maze_ing.sh errors perfect   -> only these parts         #
#      (parts: submission makefile code errors config perfect default seed     #
#              display package)                                                #
#                                                                              #
#  - On Windows (Git Bash), the script relaunches itself in WSL.               #
#  - The tests run on a copy of your project in /tmp, inside a pseudo          #
#    terminal, with the python3 of your PATH (activate your venv first).       #
#  - Every output file is checked by an analyzer built into the script:        #
#    format, walls, connectivity, 3x3 areas, "42", loops, shortest path.       #
#  - flake8, mypy and build are used when they are installed. Nothing is       #
#    downloaded or installed.                                                  #
#  - Do NOT put this file in your repository.                                  #
# **************************************************************************** #

# ------ Relaunch in WSL if there is no python3 (Git Bash on Windows) -------- #
if ! command -v python3 >/dev/null 2>&1 || ! python3 -c 'import pty' >/dev/null 2>&1; then
	if command -v wsl.exe >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1; then
		MSYS_NO_PATHCONV=1 exec wsl.exe --cd "$(pwd -W)" -e bash -c \
			'exec bash "$(wslpath "$0")" "$@"' "$(cygpath -m "$0")" "$@"
	fi
	echo "Error: 'python3' not found. Run this script on Linux / WSL." >&2
	exit 1
fi

if [ -t 1 ]; then
	Y=$'\e[33m'; CY=$'\e[1;36m'; BD=$'\e[1m'; D=$'\e[2m'; N=$'\e[0m'
	export AM_COLOR=1
else
	Y=''; CY=''; BD=''; D=''; N=''
	export AM_COLOR=0
fi

# ---------------------------- Banner / disclaimer --------------------------- #
# banner <title> <directory>
banner() {
	local i logo=(
		'        :::      ::::::::'
		'      :+:      :+:    :+:'
		'    +:+ +:+         +:+'
		'  +#+  +:+       +#+'
		'+#+#+#+#+#+   +#+'
		'     #+#    #+#'
		'    ###   ########.fr'
	)
	local text=('' '' "$BD$1$N" "${D}unofficial tester, single file$N" "$D$2$N" '' '')

	printf '\n'
	for i in "${!logo[@]}"; do
		if [ -n "${text[$i]}" ]; then
			printf '  %s%-25s%s    %s\n' "$CY" "${logo[$i]}" "$N" "${text[$i]}"
		else
			printf '  %s%s%s\n' "$CY" "${logo[$i]}" "$N"
		fi
	done
}

disclaimer() {
	printf '\n%s%s%s\n' "$D" '────────────────────────────────────────────────────────────────────────────' "$N"
	printf '%sDisclaimer:%s this tester is only a helper. It can miss bugs or be wrong,\n' "$Y" "$N"
	printf 'and a full OK does not mean your project will pass. It will never replace\n'
	printf 'a peer-to-peer evaluation: understand your code and be ready to explain it.\n'
}

DIR=$(pwd)
PARTS=" submission makefile code errors config perfect default seed display package "
for a in "$@"; do
	case "$PARTS" in
		*" $a "*) ;;
		*) echo "Unknown part: '$a'. Parts:$PARTS" >&2; exit 1 ;;
	esac
done
banner "A-Maze-ing tester" "$DIR"
if [ ! -f "$DIR/a_maze_ing.py" ]; then
	echo "Error: a_maze_ing.py not found. Run this script from your A-Maze-ing folder." >&2
	exit 1
fi
if ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
	echo "Error: the subject requires Python 3.10 or later ($(python3 --version 2>&1) found)." >&2
	exit 1
fi

TMP=$(mktemp -d /tmp/test_a_maze_ing.XXXXXX)
trap 'chmod -R u+rwX "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
export PYTHONDONTWRITEBYTECODE=1 PYTHONIOENCODING=utf-8 PYTHONUTF8=1

cat > "$TMP/am.py" <<'EOF'
import ast
import collections
import fcntl
import json
import os
import pty
import re
import shutil
import signal
import struct
import subprocess
import sys
import tarfile
import termios
import threading
import time
import zipfile

SRC, TMP = sys.argv[1], sys.argv[2]
PARTS = sys.argv[3:]
WORK = os.path.join(TMP, "project")
KEYS = ["WIDTH", "HEIGHT", "ENTRY", "EXIT", "OUTPUT_FILE", "PERFECT"]
SLOW = 30.0         # seconds allowed to generate one maze

COLOR = os.environ.pop("AM_COLOR", "0") == "1"
R, G, Y, B, D, N = ("\033[31m", "\033[32m", "\033[33m", "\033[1;34m",
                    "\033[2m", "\033[0m") if COLOR else ("",) * 6


# --------------------------------- Report ---------------------------------- #
COUNT = collections.Counter()


def wanted(part):
    return not PARTS or part in PARTS


def section(title):
    print("\n%s== %s ==%s" % (B, title, N), flush=True)


def short(s, n=110):
    s = re.sub(r"\s+", " ", s).strip()
    return s if len(s) <= n else s[:n] + "…"


class Line:
    """One line of the report: ko() and warn() add a message under it"""

    def __init__(self, name):
        self.name, self.kos, self.warns, self.n = name, [], [], 0

    def check(self, good, message):
        self.n += 1
        if not good:
            self.kos.append(message)
        return good

    def ko(self, message):
        self.check(False, message)

    def ok(self):
        self.n += 1

    def warn(self, message):
        if message not in self.warns:
            self.warns.append(message)

    def end(self, info=""):
        label = "  %-22s " % self.name
        if self.kos:
            COUNT["ko"] += 1
            print("%s%sKO%s" % (label, R, N))
        else:
            COUNT["ok"] += 1
            if not info and self.n > 1:
                info = "(%d tests)" % self.n
            print("%s%sOK%s%s" % (label, G, N, " %s%s%s" % (D, info, N) if info else ""))
        for m in self.kos[:6]:
            print("      %s✗%s %s" % (R, N, m))
        if len(self.kos) > 6:
            print("      %s… and %d more%s" % (D, len(self.kos) - 6, N))
        for m in self.warns[:6]:
            COUNT["warn"] += 1
            print("      %s!!%s %s" % (Y, N, m))
        sys.stdout.flush()


def skip(name, why):
    COUNT["skip"] += 1
    print("  %-22s %s-- %s%s" % (name, D, why, N), flush=True)


def read(path):
    with open(path, encoding="utf-8", errors="replace", newline="") as f:
        return f.read()


# ------------------------------ Maze analyzer ------------------------------- #
# Walls: N=1 E=2 S=4 W=8
DIRS = {"N": (0, -1, 1, 4), "E": (1, 0, 2, 8), "S": (0, 1, 4, 1), "W": (-1, 0, 8, 2)}
FULL = re.compile(r"(?:[0-9a-fA-F]+\n)+\n\d+,\d+\n\d+,\d+\n[NESW]+\n\Z")
FOUR = ["X..", "X..", "XXX", "..X", "..X"]
TWO = ["XXX", "..X", "XXX", "X..", "XXX"]


def components(cells):
    """Groups of cells that touch each other (also by a corner)"""
    left, out = set(cells), []
    while left:
        todo, group = [left.pop()], set()
        while todo:
            x, y = todo.pop()
            group.add((x, y))
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    c = (x + dx, y + dy)
                    if c in left:
                        left.remove(c)
                        todo.append(c)
        out.append(group)
    return sorted(out, key=lambda g: min(g))


def shape(group):
    x0, x1 = min(x for x, _ in group), max(x for x, _ in group)
    y0, y1 = min(y for _, y in group), max(y for _, y in group)
    return ["".join("X" if (x, y) in group else "." for x in range(x0, x1 + 1))
            for y in range(y0, y1 + 1)]


def bfs(grid, start):
    dist, todo = {start: 0}, collections.deque([start])
    while todo:
        x, y = todo.popleft()
        for dx, dy, bit, _ in DIRS.values():
            c = (x + dx, y + dy)
            if not grid[y][x] & bit and c not in dist \
                    and 0 <= c[1] < len(grid) and 0 <= c[0] < len(grid[0]):
                dist[c] = dist[(x, y)] + 1
                todo.append(c)
    return dist


class Maze:
    """Checks an output file against its configuration"""

    def __init__(self, text, cfg):
        self.errors, self.warns, self.closed, self.dead = [], [], set(), []
        self.w, self.h = int(cfg["WIDTH"]), int(cfg["HEIGHT"])
        self.entry = tuple(int(v) for v in cfg["ENTRY"].split(","))
        self.exit = tuple(int(v) for v in cfg["EXIT"].split(","))
        self.perfect = cfg["PERFECT"] == "True"
        if self.parse(text):
            self.analyze()

    def parse(self, text):
        err = self.errors.append
        if "\r" in text:
            err("the output file contains \\r characters: lines must end with \\n")
            text = text.replace("\r", "")
        if not text.endswith("\n"):
            err("the last line of the output file does not end with \\n")
        lines = text.split("\n")
        if lines and lines[-1] == "":
            lines.pop()
        if "" not in lines:
            err("no empty line after the maze in the output file")
            return False
        cut = lines.index("")
        rows, tail = lines[:cut], lines[cut + 1:]
        if len(rows) != self.h:
            err("%d rows in the output file; expected %d (HEIGHT)" % (len(rows), self.h))
            return False
        for i, r in enumerate(rows):
            if len(r) != self.w or not re.fullmatch("[0-9a-fA-F]+", r):
                err('row %d is "%s"; expected %d hexadecimal digits (WIDTH)'
                    % (i, short(r, 40), self.w))
                return False
        self.grid = [[int(c, 16) for c in r] for r in rows]
        if len(tail) != 3:
            err("%d line(s) after the empty line; expected 3 (entry, exit, path)" % len(tail))
        tail += [""] * 3
        for name, got, exp in (("entry", tail[0], self.entry), ("exit", tail[1], self.exit)):
            if got != "%d,%d" % exp:
                if got.replace(" ", "").strip("()") == "%d,%d" % exp:
                    err('%s written "%s"; expected "%d,%d"' % ((name, short(got, 30)) + exp))
                else:
                    err('%s is "%s" in the output file; expected "%d,%d" (config)'
                        % ((name, short(got, 30)) + exp))
        self.path = tail[2]
        return True

    def analyze(self):
        err, grid, w, h = self.errors.append, self.grid, self.w, self.h
        cells = [(x, y) for y in range(h) for x in range(w)]
        # walls
        holes = [(x, y, d) for x, y in cells for d, (dx, dy, bit, _) in DIRS.items()
                 if not (0 <= x + dx < w and 0 <= y + dy < h) and not grid[y][x] & bit]
        if holes:
            err("no wall on the external border: cell (%d,%d) is open to the %s%s"
                % (holes[0] + (more(holes),)))
        bad = [(x, y, d) for x, y in cells for d in "ES"
               for dx, dy, bit, back in [DIRS[d]]
               if x + dx < w and y + dy < h
               and bool(grid[y][x] & bit) != bool(grid[y + dy][x + dx] & back)]
        if bad:
            err("incoherent walls: (%d,%d) and its %s neighbour do not agree%s"
                % (bad[0] + (more(bad),)))
        # connectivity
        self.closed = {(x, y) for x, y in cells if grid[y][x] == 15}
        free = [c for c in cells if c not in self.closed]
        for name, c in (("entry", self.entry), ("exit", self.exit)):
            if c in self.closed:
                err("the %s (%d,%d) is a fully closed cell" % ((name,) + c))
        dist = bfs(grid, self.entry)
        lost = [c for c in free if c not in dist]
        if lost and self.entry not in self.closed:
            err("isolated cells: (%d,%d) cannot be reached from the entry%s"
                % (lost[0] + (more(lost),)))
        # 3x3 areas
        area = [(x, y) for y in range(h - 2) for x in range(w - 2)
                if all(not grid[y + j][x + i] & 2 for j in range(3) for i in range(2))
                and all(not grid[y + j][x + i] & 4 for j in range(2) for i in range(3))]
        if area:
            err("3x3 open area at (%d,%d)-(%d,%d)%s" % (
                area[0] + (area[0][0] + 2, area[0][1] + 2, more(area))))
        # number of passages, dead-ends (loops: unknown if the walls are wrong)
        opened = {c: [d for d, (dx, dy, bit, _) in DIRS.items()
                      if not grid[c[1]][c[0]] & bit
                      and 0 <= c[0] + dx < w and 0 <= c[1] + dy < h] for c in free}
        edges = sum(len(v) for v in opened.values()) // 2
        self.loops = edges - len(free) + 1 if not lost and not bad else None
        # like maze_analyzer.py: a dead-end only counts if one of its walls could
        # be opened (not enclosed by the "42" and the border)
        self.dead = [(x, y) for x, y in free if len(opened[(x, y)]) == 1 and any(
            grid[y][x] & bit and 0 <= x + dx < w and 0 <= y + dy < h
            and (x + dx, y + dy) not in self.closed for dx, dy, bit, _ in DIRS.values())]
        if self.perfect:
            if self.loops:
                err("PERFECT=True but the maze has %d loop(s): several paths are possible"
                    % self.loops)
        else:
            self.board()
        self.check_path(dist)

    def board(self):
        """Rules of the default mode (PERFECT=False)"""
        err, w, h = self.errors.append, self.w, self.h
        if self.loops is not None and self.loops < 2:
            err("PERFECT=False but the maze has %d loop(s); at least 2 are required"
                % self.loops)
        for c in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
            if c in self.closed:
                err("the corner (%d,%d) is closed" % c)
        middle = {(x, y) for x in ((w - 1) // 2, w // 2) for y in ((h - 1) // 2, h // 2)}
        if middle <= self.closed:
            err("the centre of the maze is closed")
        if len(self.dead) > 2:
            err("%d dead-ends, first one at (%d,%d); at most 2 are tolerated with PERFECT=False"
                % ((len(self.dead),) + self.dead[0]))

    def check_path(self, dist):
        err = self.errors.append
        if not re.fullmatch("[NESW]+", self.path):
            err('the path is "%s"; expected only the letters N, E, S, W' % short(self.path, 40))
            return
        x, y = self.entry
        for i, d in enumerate(self.path):
            dx, dy, bit, _ = DIRS[d]
            if self.grid[y][x] & bit:
                err("the path goes through a wall at step %d: %s from (%d,%d)" % (i + 1, d, x, y))
                return
            x, y = x + dx, y + dy
            if not (0 <= x < self.w and 0 <= y < self.h):
                err("the path leaves the maze at step %d" % (i + 1))
                return
        if (x, y) != self.exit:
            err("the path ends at (%d,%d), not at the exit (%d,%d)" % ((x, y) + self.exit))
        elif len(self.path) != dist.get(self.exit):
            err("the path has %d steps; the shortest one has %d"
                % (len(self.path), dist.get(self.exit)))

    def pattern(self):
        """"42" drawn with closed cells: "" when it is the one of the subject,
        "none", or "other" (to check by eye)"""
        if not self.closed:
            return "none"
        groups = [shape(g) for g in components(self.closed)]
        return "" if groups == [FOUR, TWO] else "other"


def more(items):
    return " (and %d more)" % (len(items) - 1) if len(items) > 1 else ""


# --------------------------------- Fake MLX --------------------------------- #
# Same API as the mlx Python package of the project, but the window is only a
# buffer in memory: no screen needed. The tester sends keys through files and
# gets the state of the window back.
FAKE_MLX = r'''
import json, os, re, struct, time, traceback, zlib

_DIR = os.environ["AM_MLX"]


class Mlx:
    SYNC_IMAGE_WRITABLE, SYNC_WIN_FLUSH, SYNC_WIN_COMPLETED = 1, 2, 3

    def __init__(self):
        self.win, self.img, self.hooks, self.loop, self.next = {}, {}, {}, None, 1000
        self.stop = False

    def __getattr__(self, name):
        if not name.startswith("mlx_"):
            raise AttributeError(name)
        return lambda *a: 0

    def new(self):
        self.next += 16
        return self.next

    def mlx_init(self):
        return self.new()

    def mlx_new_window(self, m, w, h, title):
        title.encode("utf-8")
        n = self.new()
        self.win[n] = [w, h, bytearray(w * h * 4), {}]
        return n

    def mlx_clear_window(self, m, w):
        self.win[w][2][:] = bytes(len(self.win[w][2]))
        self.win[w][3].clear()
        return 0

    def mlx_destroy_window(self, m, w):
        self.win.pop(w, None)
        return 0

    def mlx_pixel_put(self, m, w, x, y, color):
        ww, wh, buf, _ = self.win[w]
        if 0 <= x < ww and 0 <= y < wh:
            buf[(y * ww + x) * 4:(y * ww + x) * 4 + 4] = struct.pack("<I", color & 0xFFFFFFFF)
        return 0

    def mlx_string_put(self, m, w, x, y, color, text):
        text.encode("utf-8")
        self.win[w][3][(x, y)] = (text, color)
        return 0

    def mlx_new_image(self, m, w, h):
        n = self.new()
        self.img[n] = (w, h, bytearray(w * h * 4))
        return n

    def mlx_get_data_addr(self, i):
        w, h, buf = self.img[i]
        return memoryview(buf), 32, w * 4, 0

    def mlx_destroy_image(self, m, i):
        del self.img[i]
        return 0

    def mlx_put_image_to_window(self, m, w, i, x, y):
        ww, wh, dst, _ = self.win[w]
        iw, ih, src = self.img[i]
        x0, x1 = max(0, -x), min(iw, ww - x)
        for j in range(max(0, -y), min(ih, wh - y)):
            if x1 > x0:
                a, b = ((y + j) * ww + x + x0) * 4, (j * iw + x0) * 4
                dst[a:a + (x1 - x0) * 4] = src[b:b + (x1 - x0) * 4]
        return 0

    def mlx_png_file_to_image(self, m, name):
        try:
            with open(name, "rb") as f:
                w, h = struct.unpack(">II", f.read(24)[16:24])
        except (OSError, struct.error):
            return None, 0, 0
        return self.mlx_new_image(m, w, h), w, h

    def mlx_xpm_file_to_image(self, m, name):
        try:
            with open(name, errors="replace") as f:
                w, h = map(int, re.search(r'"\s*(\d+)\s+(\d+)\s', f.read()).groups())
        except (OSError, AttributeError):
            return None, 0, 0
        return self.mlx_new_image(m, w, h), w, h

    def mlx_mouse_get_pos(self, m):
        return 0, 0, 0

    def mlx_get_screen_size(self, m):
        return 0, 1920, 1080

    def mlx_hook(self, w, event, mask, f, param):
        self.hooks[(w, event)] = (f, param) if f else None
        return 0

    def mlx_key_hook(self, w, f, param):
        return self.mlx_hook(w, "key", 0, f, param)

    def mlx_expose_hook(self, w, f, param):
        return self.mlx_hook(w, 12, 0, f, param)

    def mlx_mouse_hook(self, w, f, param):
        return self.mlx_hook(w, "mouse", 0, f, param)

    def mlx_loop_hook(self, m, f, param):
        self.loop = (f, param) if f else None
        return 0

    def mlx_loop_exit(self, m):
        self.stop = True
        return 0

    def call(self, hook, *args):
        # the real library shows the exceptions of the callbacks and goes on
        if hook and not self.stop:
            try:
                hook[0](*args, hook[1])
            except BaseException:
                traceback.print_exc()

    def event(self, events, *args):
        for w in list(self.win):
            for e in events:
                if w in self.win:
                    self.call(self.hooks.get((w, e)), *args)

    def state(self):
        out = []
        for w, h, buf, texts in self.win.values():
            colors = set(memoryview(buf).cast("I"))
            out.append({"w": w, "h": h, "colors": len(colors),
                        "hash": zlib.crc32(repr(sorted(texts.items())).encode(),
                                           zlib.crc32(bytes(buf))),
                        "texts": [t for t, _ in texts.values()]})
        return out

    def settle(self):
        """Runs the loop hook until the image is stable (end of an animation)"""
        last, since, start = None, time.time(), time.time()
        while self.loop and not self.stop and time.time() - start < 6:
            self.call(self.loop)
            now = [zlib.crc32(bytes(w[2])) for w in self.win.values()]
            if now != last:
                last, since = now, time.time()
            elif time.time() - since > 0.3:
                break
            time.sleep(0.002)

    def answer(self, n):
        info = {"windows": self.state(), "close": any(
            h and k[1] in (17, 33) for k, h in self.hooks.items())}
        with open(os.path.join(_DIR, "tmp"), "w") as f:
            json.dump(info, f)
        os.replace(os.path.join(_DIR, "tmp"), os.path.join(_DIR, "state%d" % n))

    def mlx_loop(self, m):
        self.stop, n = False, 0
        self.event([12])
        self.settle()
        self.answer(n)
        while not self.stop:
            name = os.path.join(_DIR, "key%d" % (n + 1))
            if os.path.exists(name):
                with open(name) as f:
                    code = f.read()
                n += 1
                if code == "close":
                    self.event([17, 33])
                else:
                    self.event([2, 3, "key"], int(code))
                self.settle()
                self.answer(n)
            else:
                self.call(self.loop)
                time.sleep(0.005)
        return 0
'''


def install_fake_mlx():
    lib = os.path.join(TMP, "lib", "mlx")
    os.makedirs(lib)
    with open(os.path.join(lib, "__init__.py"), "w") as f:
        f.write("from .mlx import *\n")
    with open(os.path.join(lib, "mlx.py"), "w") as f:
        f.write(FAKE_MLX)
    old = os.environ.get("PYTHONPATH")
    ENV["PYTHONPATH"] = os.path.dirname(lib) + (os.pathsep + old if old else "")


# ------------------------------ Running it ---------------------------------- #
ANSI = re.compile(r"\x1b\[[0-9;?<>=]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[()][0-9A-Za-z]|\x1b[=>78DEHMc]")
ENV = dict(os.environ, TERM="xterm-256color", LINES="300", COLUMNS="700")
ENV.pop("PYTHONSTARTUP", None)


def become_tty():
    fcntl.ioctl(0, termios.TIOCSCTTY, 0)


class Run:
    """a_maze_ing.py running in a pseudo terminal"""

    def __init__(self, args, cwd=WORK, script="a_maze_ing.py"):
        self.master, slave = pty.openpty()
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 300, 700, 0, 0))
        self.data, self.last, self.start = b"", time.time(), time.time()
        COUNTER[0] += 1
        self.mlx = os.path.join(TMP, "mlx%d" % COUNTER[0])
        os.mkdir(self.mlx)
        self.p = subprocess.Popen(["python3", script] + args, cwd=cwd,
                                  env=dict(ENV, AM_MLX=self.mlx),
                                  stdin=slave, stdout=slave, stderr=slave,
                                  start_new_session=True, preexec_fn=become_tty)
        os.close(slave)
        self.reader = threading.Thread(target=self.drain, daemon=True)
        self.reader.start()

    def drain(self):
        while True:
            try:
                chunk = os.read(self.master, 65536)
            except OSError:
                return
            if not chunk:
                return
            if len(self.data) < 50000000:
                self.data += chunk
            self.last = time.time()

    def running(self):
        return self.p.poll() is None

    def text(self, start=0):
        return ANSI.sub("", self.data[start:].decode("utf-8", "replace")).replace("\r", "")

    def send(self, data):
        try:
            os.write(self.master, data)
        except OSError:
            pass

    def idle(self, quiet=0.4, limit=5.0):
        """Waits until nothing is printed for <quiet> seconds"""
        end, self.last = time.time() + limit, time.time()
        while time.time() < end and time.time() - self.last < quiet:
            if not self.running():
                self.reader.join(0.5)
                return
            time.sleep(0.02)

    def crash(self):
        """Last line of a traceback, or name of the signal"""
        t = self.text()
        if "Traceback (most recent call last)" in t:
            tail = t[t.rindex("Traceback (most recent call last)"):]
            where = re.findall(r'File "([^"]+)", line (\d+)', tail)
            mine = [(os.path.relpath(f, WORK), n) for f, n in where if f.startswith(WORK)]
            errs = re.findall(r"^[A-Za-z_][\w.]*(?:Error|Exception|Interrupt|Exit|Warning)\b.*|"
                              r"^[A-Za-z_][\w.]*: .*", tail, re.M)
            return "%s%s" % (short(errs[-1]) if errs else "exception",
                             " (%s:%s)" % mine[-1] if mine else "")
        if not self.running() and self.p.returncode < 0 and not self.killed:
            return "killed by %s" % signal.Signals(-self.p.returncode).name
        return ""

    killed = False

    def close(self):
        if self.running():
            self.killed = True
            for sig in (signal.SIGTERM, signal.SIGKILL):
                try:
                    os.killpg(self.p.pid, sig)
                except OSError:
                    pass
                try:
                    self.p.wait(0.5)
                    break
                except subprocess.TimeoutExpired:
                    continue
        self.reader.join(0.5)
        try:
            os.close(self.master)
        except OSError:
            pass


COUNTER = [0]
EXTRA = {}          # extra keys of the default configuration, when they are needed


def config(w=20, h=15, entry=None, exit_=None, perfect=True, **more_keys):
    COUNTER[0] += 1
    cfg = {"WIDTH": str(w), "HEIGHT": str(h),
           "ENTRY": "%d,%d" % (entry or (0, 0)),
           "EXIT": "%d,%d" % (exit_ or (w - 1, h - 1)),
           "OUTPUT_FILE": "am_out_%d.txt" % COUNTER[0],
           "PERFECT": str(perfect)}
    cfg.update(EXTRA)
    cfg.update({k: str(v) for k, v in more_keys.items()})
    return cfg


def write_config(content):
    name = "am_config_%d.txt" % COUNTER[0]
    if isinstance(content, dict):
        content = "".join("%s=%s\n" % kv for kv in content.items())
    if isinstance(content, str):
        content = content.encode()
    with open(os.path.join(WORK, name), "wb") as f:
        f.write(content)
    return name


def wait_file(run, path, old=None, limit=SLOW):
    """Waits for a complete output file; returns its text or None"""
    size, since, nudged = None, time.time(), False
    while True:
        now, text = time.time(), None
        try:
            text = read(path)
        except OSError:
            pass
        if text == old:
            text = None
        alive = run.running()
        if text is not None:
            if text != size:
                size, since = text, now
            elif not alive or now - since > (0.1 if FULL.match(text) else 2.0):
                return text
        elif not alive:
            return None
        elif not nudged and now - run.start > limit / 2 and now - run.last > 2:
            run.send(b"\x04")       # maybe waiting for an input
            nudged = True
        if now - run.start > limit:
            return text
        time.sleep(0.02)


def generate(cfg, content=None, keep=False, old=None, args=None):
    """Runs the program on a configuration: (output file or None, problem, run)"""
    path = os.path.join(WORK, cfg["OUTPUT_FILE"])
    if old is not None:
        with open(path, "w") as f:
            f.write(old)
    run = Run(args or [write_config(cfg if content is None else content)])
    text = wait_file(run, path, old)
    run.idle(0.25, 4)
    problem = run.crash()
    if problem:
        problem = "crash: " + problem
    elif text is None:
        if run.running():
            problem = "no output file after %d s" % SLOW
        else:
            problem = 'no output file; the program says: "%s"' % (
                short(run.text()) or "(nothing)")
    if not keep:
        run.close()
    return text, problem, run


def name_of(cfg):
    return "%sx%s, %s -> %s, PERFECT=%s" % (
        cfg["WIDTH"], cfg["HEIGHT"], cfg["ENTRY"], cfg["EXIT"], cfg["PERFECT"])


def maze_test(line, cfg, content=None, refuse=False, need42=None, old=None, seen=None):
    """One generation, with every check of the analyzer. refuse: a clean error
    message is also accepted. need42: True (must be there), False (the maze is
    too small: a message is expected)."""
    text, problem, run = generate(cfg, content, old=old)
    if text is None or problem:
        clean = text is None and not problem.startswith("crash") \
            and not run.killed and run.text().strip()
        if refuse and clean:
            line.warn('%s refused: "%s"' % (name_of(cfg), short(run.text(), 80)))
            return None
        line.ko("%s: %s" % (name_of(cfg), problem))
        if text is None:
            return None
    m = Maze(text, cfg)
    line.n += 1
    for e in m.errors[:3]:
        line.ko("%s: %s" % (name_of(cfg), e))
    for w in m.warns:
        line.warn("%s: %s" % (name_of(cfg), w))
    if hasattr(m, "grid"):
        pat = m.pattern()
        if need42 and pat == "none":
            line.ko('%s: no "42" (no fully closed cell)' % name_of(cfg))
        elif pat == "other" and seen is not None:
            seen.append(m)
        if need42 is False and pat == "none" and not re.search(
                r"(?i)too small|(42|pattern|motif).*(small|omit|not|n't|no |skip|without|error|"
                r"warning|unable|petit|impossible|pas)|(small|omit|not|n't|no |skip|without|error|"
                r"warning|unable|petit|impossible|pas).*(42|pattern|motif)", run.text()):
            line.ko('%s: the "42" is omitted without any message on the console' % name_of(cfg))
    return m


def show_pattern(line, seen):
    """The closed cells are not the usual drawing: show them once"""
    if seen:
        m = seen[0]
        rows = shape(m.closed)
        line.warn('closed cells that are not the "42" of the subject: check it by eye')
        return ["        " + r.replace("X", "██").replace(".", "  ") for r in rows[:20]]
    return []


# ----------------------------- Copy of the project -------------------------- #
def ignored(folder, names):
    out = [n for n in names if n in (".git", "__pycache__", ".mypy_cache", "node_modules")]
    out += [n for n in names if os.path.exists(os.path.join(folder, n, "pyvenv.cfg"))]
    out += [n for n in names if not os.path.isdir(os.path.join(folder, n))
            and not os.path.isfile(os.path.join(folder, n))]
    return out


shutil.copytree(SRC, WORK, ignore=ignored)
FILES = sorted(os.path.relpath(os.path.join(d, f), WORK)
               for d, _, fs in os.walk(WORK) for f in fs)
PY = [f for f in FILES if f.endswith(".py")]
SOURCES = {f: read(os.path.join(WORK, f)) for f in PY}
README = read(os.path.join(WORK, "README.md")) if "README.md" in FILES else None


def parse_config(text):
    pairs = {}
    for ln in text.splitlines():
        ln = ln.strip()
        if ln and not ln.startswith("#") and "=" in ln:
            k, v = ln.split("=", 1)
            pairs[k.strip()] = v.strip()
    return pairs


def default_configs():
    out = []
    for f in FILES:
        path = os.path.join(WORK, f)
        if f.endswith((".py", ".md", ".whl", ".gz")) or os.path.getsize(path) > 20000:
            continue
        pairs = parse_config(read(path))
        if "WIDTH" in pairs and "HEIGHT" in pairs:
            out.append((f, pairs))
    return sorted(out, key=lambda c: (c[0].count("/"), c[0] != "config.txt", c[0]))


CONFIGS = default_configs()


def tracked():
    """Files of the git repository, or None"""
    p = subprocess.run(["git", "-C", SRC, "ls-files"], capture_output=True, text=True) \
        if shutil.which("git") else None
    return p.stdout.splitlines() if p and p.returncode == 0 and p.stdout else None


def has_module(name):
    return subprocess.run(["python3", "-c", "import " + name], capture_output=True,
                          cwd=TMP).returncode == 0


# -------------------------------- Submission -------------------------------- #
def part_submission():
    section("Submission")
    ln = Line("README.md")
    if README is None:
        ln.ko("README.md missing (mandatory)")
    else:
        first = README.split("\n")[0].strip()
        ln.check(re.fullmatch(r"[*_]This project has been created as part of the 42 curriculum "
                              r"by .+[*_]", first),
                 "first line must be in italics: *This project has been created as part of the "
                 "42 curriculum by <login1>[, <login2>[...]].*")
        titles = "\n".join(re.findall(r"^#+.*", README, re.M))
        for s, rx in (("Description", "description"), ("Instructions", "instructions"),
                      ("Resources", "ress?ources")):
            ln.check(re.search(rx, titles, re.I), "missing section: %s" % s)
        for s, rx in (("the use of AI", r"\bAI\b|\bIA\b|artificial|artificielle"),
                      ("the format of the config file", r"\bWIDTH\b"),
                      ("the maze generation algorithm", r"(?i)algorith?m"),
                      ("the reusable module", r"(?i)reus|réutilis|mazegen"),
                      ("the roles of the team members", r"(?i)\brole|rôle|team|équipe"),
                      ("the planning", r"(?i)plan")):
            if not re.search(rx, README):
                ln.warn("nothing found about %s (required by the subject)" % s)
    ln.end()

    ln = Line("LICENSE.md")
    if ln.check("LICENSE.md" in FILES, "LICENSE.md missing at the root (mandatory)"):
        ln.check(read(os.path.join(WORK, "LICENSE.md")).strip(), "LICENSE.md is empty")
    ln.end()

    ln = Line(".gitignore")
    if ln.check(".gitignore" in FILES, ".gitignore missing"):
        ig = read(os.path.join(WORK, ".gitignore"))
        for name, rx in (("__pycache__", r"__pycache__|\*\.py\[|\*\.pyc"),
                         (".mypy_cache", "mypy_cache")):
            if not re.search(rx, ig):
                ln.warn("%s is not ignored" % name)
    ln.end()

    ln = Line("default config")
    if ln.check(CONFIGS, "no default configuration file found (WIDTH=..., HEIGHT=...)"):
        miss = [k for k in KEYS if k not in CONFIGS[0][1]]
        ln.check(not miss, "%s: missing key(s): %s" % (CONFIGS[0][0], " ".join(miss)))
    ln.end(CONFIGS[0][0] if CONFIGS else "")

    files = tracked()
    if files is None:
        skip("git", "not a git repository")
    else:
        ln = Line("git")
        ln.check(not [f for f in files if f.endswith("pyvenv.cfg") or "/site-packages/" in f],
                 "a virtual environment is committed")
        if [f for f in files if "__pycache__" in f or ".mypy_cache" in f]:
            ln.warn("__pycache__ / .mypy_cache files are committed")
        for f in ("a_maze_ing.py", "Makefile", "README.md", "LICENSE.md"):
            if f in FILES and f not in files:
                ln.warn("%s exists but is not committed" % f)
        ln.end()


# --------------------------------- Makefile --------------------------------- #
LINT = ["--warn-return-any", "--warn-unused-ignores", "--ignore-missing-imports",
        "--disallow-untyped-defs", "--check-untyped-defs"]


def make(*args):
    try:
        p = subprocess.run(["make"] + list(args), cwd=WORK, capture_output=True, text=True,
                           stdin=subprocess.DEVNULL, timeout=60, errors="replace")
        return p.returncode, p.stdout + p.stderr
    except subprocess.TimeoutExpired:
        return -1, "timeout"


def part_makefile():
    section("Makefile")
    if "Makefile" not in FILES:
        ln = Line("Makefile")
        ln.ko("Makefile missing (mandatory)")
        ln.end()
        return
    if not shutil.which("make"):
        skip("Makefile", "make is not installed")
        return
    want = {"install": (r"pip|uv\b|poetry|conda|pdm", "does not install anything"),
            "run": (r"a_maze_ing", "does not run a_maze_ing.py"),
            "debug": (r"pdb", "does not use a debugger (pdb)"),
            "clean": None, "lint": None}
    # -B: also shows the commands of rules that are already up to date
    for rule, rx in want.items():
        ln = Line(rule)
        code, out = make("-n", "-B", rule)
        if ln.check(code == 0, "make %s: %s" % (rule, short(out))):
            if rx and not re.search(rx[0], out):
                ln.warn("make -n %s: it seems that it %s" % (rule, rx[1]))
            if rule == "lint":
                ln.check("flake8" in out, "make lint does not run flake8")
                if ln.check("mypy" in out, "make lint does not run mypy") \
                        and "--strict" not in out:
                    miss = [f for f in LINT if f not in out]
                    ln.check(not miss, "make lint: missing mypy flag(s): %s" % " ".join(miss))
            if rule == "clean":
                made = [os.path.join(WORK, d) for d in ("__pycache__", ".mypy_cache")]
                for d in made:
                    os.makedirs(d, exist_ok=True)
                    open(os.path.join(d, "x.pyc"), "w").close()
                code, out = make("clean")
                ln.check(code == 0, "make clean fails: %s" % short(out))
                left = [os.path.basename(d) for d in made
                        if os.path.exists(os.path.join(d, "x.pyc"))]
                ln.check(not left, "make clean does not remove %s" % " ".join(left))
                gone = [f for f in SOURCES if not os.path.exists(os.path.join(WORK, f))]
                ln.check(not gone, "make clean removes source files: %s" % " ".join(gone[:3]))
                for d in made:
                    shutil.rmtree(d, ignore_errors=True)
        ln.end("(not run)" if rule in ("install", "run", "debug") else "")
    # make clean may have removed files that the next parts need
    shutil.copytree(SRC, WORK, ignore=ignored, dirs_exist_ok=True)


# ----------------------------------- Code ----------------------------------- #
def tool(name, args):
    ln = Line(name)
    try:
        p = subprocess.run(["python3", "-m"] + args, cwd=WORK, capture_output=True, text=True,
                           timeout=300, errors="replace")
    except subprocess.TimeoutExpired:
        skip(name, "timeout")
        return
    if p.returncode:
        for m in (p.stdout + p.stderr).strip().splitlines():
            if not m.startswith("Found "):
                ln.ko(short(m, 140))
        ln.check(ln.kos, "%s fails" % name)
    ln.end("no error")


def part_code():
    section("Code")
    trees = {}
    ln = Line("syntax")
    for f, src in SOURCES.items():
        try:
            trees[f] = ast.parse(src)
            ln.ok()
        except SyntaxError as e:
            ln.ko("%s:%s: %s" % (f, e.lineno, e.msg))
    ln.end("(%d files)" % len(SOURCES))

    if has_module("flake8"):
        tool("flake8", ["flake8", "."])
    else:
        skip("flake8", "not installed (pip install flake8)")
    if has_module("mypy"):
        tool("mypy", ["mypy", ".", "--cache-dir=/dev/null"] + LINT)
    else:
        skip("mypy", "not installed (pip install mypy)")

    funcs = (ast.FunctionDef, ast.AsyncFunctionDef)
    hints, docs = Line("type hints"), Line("docstrings")
    for f, tree in trees.items():
        methods = {s for n in ast.walk(tree) if isinstance(n, ast.ClassDef) for s in n.body}
        for n in ast.walk(tree):
            if isinstance(n, funcs + (ast.ClassDef,)):
                if ast.get_docstring(n):
                    docs.ok()
                elif not n.name.startswith("_"):
                    docs.ko("%s:%d: %s has no docstring" % (f, n.lineno, n.name))
            if not isinstance(n, funcs):
                continue
            a = n.args
            params = a.posonlyargs + a.args
            static = any(isinstance(d, ast.Name) and d.id == "staticmethod"
                         for d in n.decorator_list)
            if n in methods and not static:
                params = params[1:]
            params = params + a.kwonlyargs + [x for x in (a.vararg, a.kwarg) if x]
            miss = [p.arg for p in params if p.annotation is None]
            hints.check(not miss, "%s:%d: %s(): no type hint for %s"
                        % (f, n.lineno, n.name, ", ".join(miss)))
            hints.check(n.returns is not None or (n.name == "__init__" and params),
                        "%s:%d: %s(): no return type hint" % (f, n.lineno, n.name))
    hints.end()
    docs.end()


# --------------------------------- First run -------------------------------- #
def first_run():
    """Is the program usable at all? Extra keys are used only if needed."""
    section("First run")
    ln = Line("mandatory keys only")
    cfg = config()
    text, problem, run = generate(cfg)
    if text is not None:
        if problem:
            ln.ko(problem)
        ln.end("python3 a_maze_ing.py <config>")
        return True
    if "ModuleNotFoundError" in problem:
        ln.ko(problem)
        ln.ko("activate the virtual environment of the project, then run this tester again")
        ln.end()
        return False
    ln.ko("%s: %s" % (name_of(cfg), problem))
    extra = {k: v for k, v in (CONFIGS[0][1] if CONFIGS else {}).items() if k not in KEYS}
    if extra:
        EXTRA.update(extra)
        if generate(config())[0] is not None:
            ln.ko("it only works with the extra key(s) %s: they must be optional. "
                  "The next tests use them." % " ".join(extra))
            ln.end()
            return True
        EXTRA.clear()
    ln.end()
    return False


# ---------------------------------- Errors ---------------------------------- #
def error_run(args, out=None):
    """(problem or "", run) for a run that must stop with an error message"""
    path = os.path.join(WORK, out) if out else None
    run = Run(args)
    status = ""
    while run.running():
        now = time.time()
        if path and os.path.isfile(path) and os.path.getsize(path):
            status = "accepted: a maze is generated"
            break
        if run.data and now - run.last > 2:
            break                       # message printed, still waiting for something
        if now - run.start > 10:
            status = "no error message after 10 s"
            break
        time.sleep(0.02)
    run.idle(0.1, 1)
    if path and not status and os.path.isfile(path) and os.path.getsize(path):
        status = "accepted: a maze is generated"
    crash = run.crash()
    if crash:
        status = "crash: " + crash
    elif not status and not run.text().strip():
        status = "stops without any error message"
    run.zero = not run.running() and run.p.returncode == 0
    run.close()
    return status, run


def part_errors():
    section("Error handling")
    zero = []

    def group(name, cases):
        ln = Line(name)
        for desc, change in cases:
            cfg = config()
            content = change(cfg)
            out = cfg.get("OUTPUT_FILE")
            if content is None:
                content = cfg
            status, run = error_run([write_config(content)],
                                    out if out and "/" not in out else None)
            ln.check(not status, "%s: %s" % (desc, status))
            if not status and run.zero:
                zero.append(desc)
        ln.end()

    def put(key, value):
        def change(cfg):
            cfg[key] = value
        return "%s=%s" % (key, value), change

    def drop(key):
        def change(cfg):
            del cfg[key]
        return "no %s" % key, change

    ln = Line("arguments")
    for desc, args in (("no argument", []), ("missing config file", ["am_nothing_here.txt"]),
                       ("the config is a folder", ["."]), ("empty argument", [""])):
        status, run = error_run(args)
        ln.check(not status, "%s: %s" % (desc, status))
        if not status and run.zero:
            zero.append(desc)
    cfg = config()
    status, _ = error_run([write_config(cfg), "extra"], cfg["OUTPUT_FILE"])
    if status.startswith("accepted"):
        ln.warn("two arguments: accepted (the config file must be the only argument)")
    else:
        ln.check(not status, "two arguments: " + status)
    if os.geteuid() != 0:
        name = write_config(config())
        os.chmod(os.path.join(WORK, name), 0)
        status, _ = error_run([name])
        ln.check(not status, "unreadable config file (chmod 000): " + status)
        os.chmod(os.path.join(WORK, name), 0o600)
    ln.end()

    # PERFECT=False is the default mode: a config without PERFECT may be accepted
    group("missing keys", [drop(k) for k in KEYS if k != "PERFECT"])
    ln = Line("missing PERFECT")
    cfg = config()
    del cfg["PERFECT"]
    status, _ = error_run([write_config(cfg)], cfg["OUTPUT_FILE"])
    ln.check(not status or status.startswith("accepted"), "no PERFECT: " + status)
    ln.end("accepted: PERFECT=False is the default" if status else "")

    group("bad syntax", [
        ("empty file", lambda c: ""),
        ("only comments", lambda c: "# WIDTH=20\n# HEIGHT=15\n"),
        ("a line without =", lambda c: "".join(
            "%s=%s\n" % kv for kv in c.items()) + "HELLO WORLD\n"),
        ("KEY:VALUE", lambda c: "".join("%s:%s\n" % kv for kv in c.items())),
        ("binary file", lambda c: bytes(range(256)) * 4)])
    group("bad sizes", [put(k, v) for k in ("WIDTH", "HEIGHT")
                        for v in ("abc", "", "0", "-5", "10.5")])
    group("bad coordinates", [put(*kv) for kv in (
        ("ENTRY", "0"), ("ENTRY", ""), ("ENTRY", "a,b"), ("ENTRY", "1,2,3"), ("ENTRY", "-1,0"),
        ("ENTRY", "20,0"), ("ENTRY", "0,15"), ("EXIT", "5;5"), ("EXIT", "20,14"),
        ("EXIT", "19,15"), ("EXIT", "19,-1"), ("EXIT", "1000,1000"))]
        + [("ENTRY and EXIT identical", put("EXIT", "0,0")[1])])
    group("bad PERFECT", [put("PERFECT", v) for v in ("maybe", "")])
    os.makedirs(os.path.join(WORK, "am_folder"), exist_ok=True)
    group("bad OUTPUT_FILE", [put("OUTPUT_FILE", v) for v in (
        "", "am_no_such_folder/maze.txt", "am_folder/")])
    if zero:
        ln = Line("exit status")
        ln.warn("the exit status is 0 after an error (%s): not required, but 1 is usual" % zero[0])
        ln.end()


# ------------------------------ Valid configs ------------------------------- #
def part_config():
    section("Valid configurations")

    def lines(cfg, sep="="):
        return ["%s%s%s" % (k, sep, v) for k, v in cfg.items()]

    ln = Line("comments")
    cfg = config()
    maze_test(ln, cfg, "# a comment\n#WIDTH=3\n" + "\n# KEY=VALUE\n".join(lines(cfg)) + "\n# end\n")
    ln.end()
    ln = Line("order of the keys")
    cfg = config()
    maze_test(ln, cfg, "\n".join(reversed(lines(cfg))) + "\n")
    ln.end()
    ln = Line("no final newline")
    cfg = config()
    maze_test(ln, cfg, "\n".join(lines(cfg)))
    ln.end()

    # Not in the subject: a clean error is accepted
    ln = Line("empty lines, spaces")
    for sep, end in (("=", "\n\n"), (" = ", "\n"), ("=", " \n"), ("=", "\r\n")):
        cfg = config()
        maze_test(ln, cfg, end.join(lines(cfg, sep)) + end, refuse=True)
    ln.end()

    ln = Line("absolute paths")
    cfg = config()
    cfg["OUTPUT_FILE"] = os.path.join(TMP, "am_absolute.txt")
    name = os.path.join(TMP, "other name.cfg")
    with open(name, "w") as f:
        f.write("\n".join(lines(cfg)) + "\n")
    text, problem, _ = generate(cfg, args=[name])
    ln.check(text is not None and not problem, "config and output file outside the project: %s"
             % problem)
    ln.end()

    ln = Line("existing output file")
    cfg = config()
    maze_test(ln, cfg, old="OLD CONTENT\n" * 2000)
    ln.end()

    if CONFIGS:
        ln = Line("default config")
        name, pairs = CONFIGS[0]
        out = pairs.get("OUTPUT_FILE", "")
        path = os.path.join(WORK, out)
        if ln.check(out and all(k in pairs for k in KEYS), "%s: missing key(s)" % name):
            if os.path.isfile(path):
                os.remove(path)
            try:
                Maze("", pairs)         # ValueError if a value is wrong
                text, problem, _ = generate(pairs, args=[name])
                if ln.check(text is not None and not problem, "%s: %s" % (name, problem)):
                    maze = Maze(text, pairs)
                    for e in maze.errors:
                        ln.ko("%s: %s" % (name, e))
            except ValueError:
                ln.ko("%s: unreadable values" % name)
        ln.end(name)


# ----------------------------------- Mazes ---------------------------------- #
def part_mazes(perfect):
    section("PERFECT=%s%s" % (perfect, "" if perfect else " (default mode, Pac-Man board)"))
    seen, drawn = [], []
    first = None

    ln = Line("20x15")
    for _ in range(4):
        first = maze_test(ln, config(perfect=perfect), need42=True, seen=seen) or first
    drawn = show_pattern(ln, seen)
    ln.end()
    for row in drawn:
        print(row)

    for name, tests in (
            ("other sizes", [(25, 20, (1, 1), (19, 14)), (15, 15, None, None),
                             (21, 12, None, None), (12, 30, None, None), (40, 30, None, None)]),
            ("entry and exit", [(20, 15, (19, 14), (0, 0)), (20, 15, (0, 0), (1, 0)),
                                (20, 15, (0, 14), (19, 0)), (20, 15, (3, 2), (3, 12))])):
        ln = Line(name)
        for w, h, a, b in tests:
            maze_test(ln, config(w, h, a, b, perfect), need42=True)
        ln.end()

    ln = Line("large (100x100)")
    start = time.time()
    maze_test(ln, config(100, 100, perfect=perfect), refuse=True, need42=True)
    ln.end("(%.1f s)" % (time.time() - start))

    # A "42" needs at least 7x5 cells: here it cannot fit
    ln = Line("too small for the 42")
    for w, h in ((5, 5), (6, 4)):
        maze_test(ln, config(w, h, perfect=perfect), need42=False)
    ln.end()
    if perfect:
        ln = Line("tiny")
        for w, h in ((2, 2), (3, 3), (2, 1), (10, 1), (1, 10)):
            maze_test(ln, config(w, h), refuse=True)
        ln.end()

    if first and first.closed:
        ln = Line("entry inside the 42")
        a, b = min(first.closed), max(first.closed)
        for e, x in ((a, None), (None, b)):
            maze_test(ln, config(20, 15, e, x, perfect), refuse=True)
        ln.warns = []           # refusing it cleanly is fine
        ln.end()
    if not perfect and first and hasattr(first, "grid"):
        if first.dead:
            skip("bonus: no dead-end", "%d dead-end(s) in the 20x15 maze" % len(first.dead))
        else:
            ln = Line("bonus: no dead-end")
            for _ in range(5):
                m = maze_test(ln, config(20, 15, perfect=False))
                ln.check(not m or not m.dead, "%d dead-end(s)" % len(m.dead if m else []))
            ln.end()


# ----------------------------------- Seed ----------------------------------- #
def part_seed():
    section("Random and seed")
    ln = Line("random")
    texts = {generate(config())[0] for _ in range(3)}
    if len(texts) == 1:
        if any(re.search("seed", k, re.I) for k in EXTRA):
            ln.warn("not tested: the seed of the default config is used")
        else:
            ln.warn("3 runs without a seed give the same maze: is there a fixed default seed?")
    ln.end()

    found = [k for _, c in CONFIGS for k in c if re.search("seed", k, re.I)]
    for f, _ in CONFIGS:
        found += re.findall(r"^#\s*(\w*seed\w*)\s*=", read(os.path.join(WORK, f)), re.I | re.M)
    found += re.findall(r"\b(\w*SEED\w*)\s*=", README or "")
    key = found[0] if found else "SEED"
    ln = Line("seed (%s=)" % key)
    for perfect in (True, False):
        a, b, c = (generate(config(perfect=perfect, **{key: s})) for s in (42, 42, 43))
        if a[0] is None or b[0] is None or c[0] is None:
            if found:
                ln.ko("%s=42: %s" % (key, a[1] or b[1] or c[1]))
        elif a[0] != b[0]:
            if found:
                ln.ko("%s=42 twice, PERFECT=%s: two different mazes" % (key, perfect))
        else:
            found = found or [key]
            ln.check(a[0] != c[0], "%s=42 and %s=43 give the same maze" % (key, key))
    if not found:
        skip(ln.name, "no seed key found in the config or the README: show it in the defense")
    else:
        ln.end()


# ---------------------------------- Display --------------------------------- #
USES_MLX = any(re.search(r"^\s*(?:from|import)\s+\w*mlx", s, re.M | re.I)
               for s in SOURCES.values())
ACTIONS = {"regenerate": r"re-?\s?gen|new\b|generate|another|nouveau",
           "path": r"path|solution|solve|chemin",
           "colours": r"colou?r|couleur|theme",
           "quit": r"quit|exit|leave"}


def find_key(text, action):
    """Key of an action in a menu: "1. Re-generate", "[r] New maze", "press r to ..." """
    rx = ACTIONS[action]
    found = re.findall(r"(?im)(?:^|[\s\[(<'\"|/])([a-z0-9])[\])>'\".:=\-]{1,3}\s*"
                       r"(?:[\w/\-]+[ /]+){0,4}?(?:%s)" % rx, text)
    found += re.findall(r"(?i)(?:press|type|key)\s+['\"\[(]?([a-z0-9])['\"\])]?\s+(?:to|for)\s+"
                        r"(?:[\w/\-]+[ /]+){0,3}?(?:%s)" % rx, text)
    return found[-1] if found else None


def press(run, key):
    """Sends a key (then Enter if nothing happens); returns what is printed"""
    start = len(run.data)
    run.send(key.encode())
    run.idle(0.4, 8)
    if run.running() and len(run.text(start).strip()) <= len(key):
        start = len(run.data)
        run.send(b"\n")
        run.idle(0.5, 8)
    return run.data[start:].decode("utf-8", "replace")


class Window:
    """Window of the fake MLX, driven by files"""

    def __init__(self, run):
        self.run, self.n = run, 0
        self.state = self.wait(15)

    def wait(self, limit=10):
        path, end = os.path.join(self.run.mlx, "state%d" % self.n), time.time() + limit
        while time.time() < end:
            if os.path.exists(path):
                self.run.idle(0.1, 1)
                return json.loads(read(path))
            if not self.run.running():
                break
            time.sleep(0.02)
        return None

    def press(self, code):
        """Sends a key; returns the new image, or None if the program stops"""
        self.n += 1
        tmp = os.path.join(self.run.mlx, "sent")
        with open(tmp, "w") as f:
            f.write(str(code))
        os.replace(tmp, os.path.join(self.run.mlx, "key%d" % self.n))
        self.state = self.wait()
        return self.image()

    def image(self):
        return [w["hash"] for w in self.state["windows"]] if self.state else None


def display_mlx():
    cfg = config()
    text, problem, run = generate(cfg, keep=True)
    win = Window(run)
    if win.state is None and not problem and run.running():
        run.close()
        skip("MLX window", "mlx package not recognised: check by hand")
        return
    ln = Line("MLX window")
    problem = problem or run.crash()
    ln.check(not problem, problem)
    if ln.check(win.state and win.state["windows"], "no window is opened"):
        big = max(win.state["windows"], key=lambda w: w["w"] * w["h"])
        ln.check(big["colors"] >= 4, "only %d colour(s) in the window: walls, corridors, entry "
                 "and exit must be visible" % big["colors"])
        ln.info = "%dx%d, check by eye: walls, entry, exit, path" % (big["w"], big["h"])
    ln.end(getattr(ln, "info", ""))
    if ln.kos or not run.running():
        run.close()
        return

    # The keys: text of the window, then of the terminal, then the README
    shown = "\n".join(t for w in win.state["windows"] for t in w["texts"]) + "\n" + run.text()
    doc = re.sub(r"[*`]|</?kbd>", "", README or "")
    doc = re.sub(r"\|\s*(\w)\s*\|", r"\n\1: ", doc)
    keys = {a: (find_key(shown, a) or find_key(doc, a) or "").lower() for a in ACTIONS}
    path = os.path.join(WORK, cfg["OUTPUT_FILE"])
    for action, label in (("regenerate", "new maze"), ("path", "show / hide the path"),
                          ("colours", "wall colours")):
        key = keys[action]
        if not key:
            skip(label, "key not found in the window, the terminal or the README")
            continue
        ln = Line(label)
        images = [win.image()]
        for _ in range(2):
            images.append(win.press(ord(key)))
            crash = run.crash()
            if not ln.check(not crash, 'key "%s": crash: %s' % (key, crash)):
                break
            if not ln.check(images[-1] is not None, 'key "%s": the program stops' % key):
                break
        if not ln.kos:
            ln.check(images[0] != images[1] or images[1] != images[2],
                     'key "%s": nothing changes in the window' % key)
            if action == "path" and images[0] != images[2]:
                ln.warn('key "%s" twice does not come back to the same image' % key)
            if action == "regenerate":
                now = read(path)
                if now == text:
                    ln.warn("the output file still contains the first maze")
                else:
                    for e in Maze(now, cfg).errors[:3]:
                        ln.ko("output file after a new maze: " + e)
        ln.end('key "%s"' % key)
        if not run.running():
            run.close()
            return

    ln = Line("other keys")
    used = {ord(k) for k in keys.values() if k}
    for code in (0xffe1, 0xff51, 0xff52, 0xffbe, 0x20, 0xff0d, ord("z"), 0xfe03, 0x1008ff13):
        if code not in used:
            win.press(code)
            crash = run.crash()
            if not ln.check(not crash, "key code %d: crash: %s" % (code, crash)) \
                    or not run.running():
                break
    ln.end()

    ln = Line("quit")
    for code in [ord(k) for k in keys["quit"]] + [0xff1b, "close"]:
        if run.running() and not run.crash():
            if code == "close" and win.state and not win.state["close"]:
                continue
            ln.info = {0xff1b: "Escape", "close": "window closed"}.get(code) or 'key "%c"' % code
            win.press(code)
            end = time.time() + 2
            while run.running() and time.time() < end:
                time.sleep(0.05)
    crash = run.crash()
    ln.check(not crash, "crash: " + crash)
    ln.check(crash or not run.running(), "still running after the quit key, Escape and closing "
             "the window")
    ln.end(getattr(ln, "info", ""))
    run.close()


def part_display():
    section("Display")
    if USES_MLX:
        display_mlx()
        return
    cfg = config()
    text, problem, run = generate(cfg, keep=True)
    path = os.path.join(WORK, cfg["OUTPUT_FILE"])
    run.idle(0.8, 10)
    screen = run.text()
    ln = Line("maze on screen")
    ln.check(not problem, problem)
    ln.check(len([x for x in screen.split("\n") if len(x.strip()) >= 20]) >= 15
             or "\x1b[" in run.data.decode("utf-8", "replace") and len(screen) > 600,
             "no 20x15 maze seems to be printed in the terminal")
    if not run.running():
        ln.ko("the program stops by itself: the user must be able to interact with it")
    ln.end("check by eye: walls, entry, exit, path")
    if not run.running():
        run.close()
        return

    keys = {a: find_key(screen, a) for a in ACTIONS}

    def alive(ln, what):
        crash = run.crash()
        if crash:
            ln.ko("%s: crash: %s" % (what, crash))
        elif not run.running():
            ln.ko("%s: the program stops" % what)
        return run.running() and not crash

    for action, label in (("regenerate", "new maze"), ("path", "show / hide the path"),
                          ("colours", "wall colours")):
        if not run.running():
            break
        key = keys[action]
        if key is None:
            skip(label, "key not found in the menu: check by hand")
            continue
        ln = Line(label)
        # "[R]" in a menu usually means the r key: lowercase first
        for key in sorted({key.lower(), key.upper()}, reverse=True):
            frames = []
            for _ in range(3):
                frames.append(press(run, key))
                if not alive(ln, 'key "%s"' % key):
                    break
                ln.ok()
            if ln.kos or frames[0] != frames[1]:
                break
        if not ln.kos:
            if frames[0] == frames[1]:
                ln.warn('key "%s" twice shows the same screen: check by eye' % key)
            if action == "regenerate":
                now = read(path)
                if now == text:
                    ln.warn("the output file still contains the first maze")
                else:
                    for e in Maze(now, cfg).errors[:3]:
                        ln.ko("output file after a new maze: " + e)
        ln.end('key "%s"' % key)

    if run.running():
        ln = Line("invalid inputs")
        for bad in ("zzz", "", "999", "-1", "é", "1 2"):
            run.send(bad.encode() + b"\n")
            run.idle(0.3, 6)
            crash = run.crash()
            if not ln.check(not crash, 'input "%s": crash: %s' % (bad, crash)) \
                    or not run.running():
                break
        ln.end()
    if run.running() and keys["quit"]:
        ln = Line("quit")
        for key in sorted({keys["quit"].lower(), keys["quit"].upper()}, reverse=True):
            if run.running():
                press(run, key)
            end = time.time() + 3
            while run.running() and time.time() < end:
                time.sleep(0.05)
        crash = run.crash()
        ln.check(not crash, "crash: " + crash)
        ln.check(crash or not run.running(), 'key "%s": still running after 3 s' % keys["quit"])
        ln.end('key "%s"' % keys["quit"])
    run.close()

    ln = Line("Ctrl-D and Ctrl-C")
    for name, code in (("Ctrl-D", b"\x04"), ("Ctrl-C", b"\x03")):
        text, problem, run = generate(config(), keep=True)
        run.idle(0.8, 10)
        size = len(run.data)
        run.send(code)
        run.idle(0.5, 3)
        crash = run.crash() if not problem else ""
        if code == b"\x04":
            ln.check(not crash, "%s: crash: %s" % (name, crash))
            ln.check(len(run.data) - size < 5000000, "Ctrl-D: endless output")
        elif crash:
            ln.warn("%s: %s" % (name, crash))
        run.close()
    ln.end()


# ---------------------------------- Package --------------------------------- #
IMPORT = r'''
import importlib, inspect, sys
sys.path.insert(0, sys.argv[1])
for name in sys.argv[2:]:
    m = importlib.import_module(name)
    for k, c in vars(m).items():
        if inspect.isclass(c) and c.__module__.split(".")[0] == name:
            try:
                sig = str(inspect.signature(c))
            except (TypeError, ValueError):
                sig = "(...)"
            print("CLASS\t%s.%s\t%s\t%s" % (name, k, sig, bool(inspect.getdoc(c))))
'''


def part_package():
    section("Reusable package")
    built = [f for f in FILES if re.fullmatch(r"mazegen-[^/]+(\.whl|\.tar\.gz)", f)]
    ln = Line("mazegen-*")
    if not built:
        other = [f for f in FILES if f.endswith((".whl", ".tar.gz"))]
        ln.ko("no mazegen-*.whl or mazegen-*.tar.gz at the root of the repository%s"
              % (" (found: %s)" % other[0] if other else ""))
    ln.end(" ".join(built))

    ln = Line("build files")
    ln.check([f for f in FILES if os.path.basename(f) in ("pyproject.toml", "setup.py",
                                                          "setup.cfg")],
             "no pyproject.toml / setup.py: the package must be rebuilt during the evaluation")
    ln.end()

    for f in sorted(built, key=lambda x: x.endswith(".gz"))[:2]:
        check_package(f)

    if not has_module("build"):
        skip("rebuild", "'build' is not installed (pip install build): do it by hand in a venv")
        return
    roots = [os.path.dirname(f) for f in FILES if os.path.basename(f) in ("pyproject.toml",
                                                                          "setup.py")]
    if roots:
        out = os.path.join(TMP, "dist")
        p = subprocess.run(["python3", "-m", "build", "--no-isolation", "-o", out],
                           cwd=os.path.join(WORK, min(roots, key=len)), capture_output=True,
                           text=True, errors="replace")
        if p.returncode and re.search("Missing dependencies|BackendUnavailable|No module named",
                                      p.stdout + p.stderr):
            skip("rebuild", "build backend not installed (setuptools, hatchling...)")
            return
        ln = Line("rebuild")
        if ln.check(p.returncode == 0, "python3 -m build fails: %s"
                    % short((p.stdout + p.stderr).strip().split("\n")[-1])):
            names = os.listdir(out)
            ln.check([n for n in names if n.startswith("mazegen-")],
                     "the files built are not called mazegen-*: %s" % " ".join(names))
        ln.end()


def check_package(name):
    path, out = os.path.join(WORK, name), os.path.join(TMP, "unpacked_" + name)
    wheel = name.endswith(".whl")
    ln = Line("wheel" if wheel else "tar.gz")
    try:
        if wheel:
            with zipfile.ZipFile(path) as z:
                z.extractall(out)
        else:
            with tarfile.open(path) as t:
                if hasattr(tarfile, "data_filter"):
                    t.extractall(out, filter="data")
                else:
                    t.extractall(out)
            out = os.path.join(out, os.listdir(out)[0])
    except (OSError, IndexError, tarfile.TarError, zipfile.BadZipFile) as e:
        ln.ko("%s cannot be opened: %s" % (name, e))
        ln.end()
        return
    inside = [os.path.relpath(os.path.join(d, f), out) for d, _, fs in os.walk(out) for f in fs]
    meta = [f for f in inside if re.fullmatch(r"[^/]+\.dist-info/METADATA|PKG-INFO", f)]
    if ln.check(meta, "%s is not a Python package (no METADATA / PKG-INFO)" % name):
        info = read(os.path.join(out, meta[0]))
        ln.check(re.search(r"^Name: *mazegen\s*$", info, re.M | re.I),
                 "the package is not called mazegen in its metadata")
        head, _, body = info.partition("\n\n")
        if len(body.strip()) < 100 and not [f for f in inside if f.endswith((".md", ".rst"))]:
            ln.warn("no documentation found in the package (README / long description): "
                    "code and documentation must both be in it")

    base = os.path.join(out, "src") if not wheel and os.path.isdir(os.path.join(out, "src")) else out
    tops = set()
    for f in os.listdir(base):
        full = os.path.join(base, f)
        if f.endswith(".py") and f not in ("setup.py", "conftest.py"):
            tops.add(f[:-3])
        elif os.path.isfile(os.path.join(full, "__init__.py")) and f not in ("tests", "test"):
            tops.add(f)
    if ln.check(tops, "no importable module in %s" % name):
        # Run far from the project: the module must not need the other files
        p = subprocess.run(["python3", "-c", IMPORT, base] + sorted(tops), cwd=TMP, text=True,
                           capture_output=True, stdin=subprocess.DEVNULL, errors="replace")
        last = (p.stderr.strip().split("\n") or [""])[-1]
        if ln.check(p.returncode == 0, "import %s fails outside the project: %s"
                    % (" ".join(sorted(tops)), short(last))):
            classes = [x.split("\t")[1:] for x in p.stdout.splitlines() if x.startswith("CLASS\t")]
            gen = [c for c in classes if re.search("maze|gen", c[0].split(".")[-1], re.I)]
            if ln.check(classes, "no class (e.g. MazeGenerator) in %s" % " ".join(sorted(tops))):
                c = (gen or classes)[0]
                if c[2] != "True":
                    ln.warn("%s has no docstring" % c[0])
                ln.info = "%s%s" % (c[0], short(c[1], 90))
            if [x for x in p.stdout.splitlines() if not x.startswith("CLASS\t")]:
                ln.warn("importing the module prints something")

    # Same code as the repository?
    for f in inside:
        if f.endswith(".py") and os.path.basename(f) != "setup.py":
            tail = f[4:] if f.startswith("src/") else f
            same = [s for s in SOURCES if s == tail or s.endswith("/" + tail)]
            if same and all(SOURCES[s] != read(os.path.join(out, f)) for s in same):
                ln.warn("%s is not the same as in your sources: rebuild the package" % tail)
    ln.end(getattr(ln, "info", ""))


# ------------------------------------ Main ---------------------------------- #
def main():
    xvfb = None
    if wanted("submission"):
        part_submission()
    if wanted("makefile"):
        part_makefile()
    if wanted("code"):
        part_code()
    runtime = [p for p in ("errors", "config", "perfect", "default", "seed", "display")
               if wanted(p)]
    if runtime:
        if USES_MLX:
            install_fake_mlx()
        if USES_MLX and shutil.which("Xvfb"):
            # if the project has its own MLX, its windows go to an invisible screen
            r, w = os.pipe()
            xvfb = subprocess.Popen(["Xvfb", "-displayfd", str(w), "-screen", "0",
                                     "1920x1080x24"], pass_fds=[w],
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            os.close(w)
            number = os.read(r, 20).decode().strip()
            os.close(r)
            if number:
                ENV["DISPLAY"] = ":" + number
                ENV.pop("WAYLAND_DISPLAY", None)
        try:
            if first_run():
                if "errors" in runtime:
                    part_errors()
                if "config" in runtime:
                    part_config()
                if "perfect" in runtime:
                    part_mazes(True)
                if "default" in runtime:
                    part_mazes(False)
                if "seed" in runtime:
                    part_seed()
                if "display" in runtime:
                    part_display()
            else:
                skip("next tests", "the program does not generate a maze")
        finally:
            if xvfb:
                xvfb.terminate()
    if wanted("package"):
        part_package()
    print("\n%sResult:%s %s%d OK%s, %s%d KO%s, %s%d warning(s)%s, %s%d skipped%s" % (
        B, N, G, COUNT["ok"], N, R, COUNT["ko"], N, Y, COUNT["warn"], N, D, COUNT["skip"], N))
    return 1 if COUNT["ko"] else 0


if __name__ == "__main__":
    sys.exit(main())
EOF

python3 "$TMP/am.py" "$DIR" "$TMP" "$@"
STATUS=$?
disclaimer
exit "$STATUS"
