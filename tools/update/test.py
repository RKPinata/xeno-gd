"""Updates xeno in a temporary project, with the addon that is in this repository.

    GODOT=/path/to/godot python3 tools/update/test.py

Serves the "newest release" from this machine, so nothing has to be published first.
"""

import http.server
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# On Windows, only a shell can run what CI calls godot.
GODOT = os.environ.get("GODOT") or shutil.which("godot") or sys.exit("Set GODOT")

# Uses xeno, waits until the update is done, and uses more of it.
GAME = """extends SceneTree

func _initialize():
	var health := X.state(100)
	var seen := []
	var scope := X.scope(func(): X.effect(func(): seen.append(health.value)))
	FileAccess.open("res://started", FileAccess.WRITE)
	while OS.get_cmdline_user_args().has("wait") and not FileAccess.file_exists("res://updated"):
		await process_frame
	health.value -= 25
	var twice := X.derived(func(): return health.value * 2)
	print("xeno works" if seen == [100, 75] and twice.value == 150 else "xeno is broken")
	scope.stop()
	quit()
"""

CHANGELOG = """# Changelog

## 0.10.0 - 2030-01-01

- Newest, with [a link](docs/guide/state.md).

## 0.9.0 - 2029-01-01

- In between.

## 0.2.0 - 2026-12-31

- Installed already.
"""


class Server(http.server.BaseHTTPRequestHandler):
    zip = None

    def do_GET(self):
        self.send_response(200 if self.zip else 404)
        self.send_header("Content-Length", str(len(self.zip or b"")))
        self.end_headers()
        self.wfile.write(self.zip or b"")

    def log_message(self, *_):
        pass


def addon(version, url):
    """The files of the addon, as if they were of this version."""
    files = {p.name: p.read_bytes() for p in (ROOT / "addons/xeno").iterdir() if not p.name.startswith("~")}
    for name, constant, value in [("x.gd", "VERSION", version), ("update.gd", "DOWNLOAD", url)]:
        pattern = rf'(const {constant}: String = )".*"'
        text, count = re.subn(pattern, rf'\1"{value}"', files[name].decode())
        assert count == 1, f"No {constant} in {name}"
        files[name] = text.encode()
    return files


def packed(files):
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w", zipfile.ZIP_DEFLATED) as out:
        for name, content in files.items():
            out.writestr("addons/xeno/" + name, content)
    return data.getvalue()


def installed(project):
    folder = project / "addons/xeno"
    # An editor on Windows makes the ones with ~.
    return {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file() and p.name[0] != "~"}


def godot(project, *args):
    done = subprocess.run([GODOT, "--headless", "--path", str(project), *args], capture_output=True, text=True, encoding="utf-8", timeout=60)
    return done.returncode, done.stdout + done.stderr


def update(project):
    return godot(project, "-s", "addons/xeno/update.gd")


def check(what, passed, output=""):
    print(("ok      " if passed else "FAILED  ") + what, flush=True)
    if not passed:
        sys.exit(output)


def main():
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Server)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{server.server_port}/xeno.zip"
    old = {**addon("0.2.0", url), "gone.gd": b"extends Node\n", "folder/gone.txt": b"old"}
    new = {**addon("0.10.0", url), "CHANGELOG.md": CHANGELOG.encode(), "folder/added.txt": b"new"}

    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as temp:
        project = Path(temp)
        (project / "project.godot").write_text('config_version=5\n\n[application]\n\nconfig/name="Test"\n')
        (project / "game.gd").write_text(GAME)
        for name, content in old.items():
            path = project / "addons/xeno" / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content)
        for _ in range(2):  # The first one may crash at its end. See native/test.sh.
            godot(project, "--import")
        old = installed(project)  # With the .uid files that Godot adds.
        code, output = godot(project, "-s", "game.gd")
        check("xeno works before the update", "xeno works" in output, output)

        future = new["xeno_core.gdextension"].replace(b"compatibility_minimum = 4.5", b'compatibility_minimum = "99.0"')
        for what, served, message in [
            ("nothing to download", None, "answered 404"),
            ("a damaged download", b"not a zip", "is damaged"),
            ("a release for a later Godot", packed({**new, "xeno_core.gdextension": future}), "needs Godot 99.0"),
            ("a file that cannot be written", packed({**new, "x.gd/file": b""}), "Cannot write"),
        ]:
            Server.zip = served
            code, output = update(project)
            check(f"{what}: says so", code == 1 and message in output and "was not updated" in output, output)
            check(f"{what}: changes nothing", installed(project) == old, output)

        Server.zip = packed(new)
        (project / "started").unlink()
        game = subprocess.Popen([GODOT, "--headless", "--path", str(project), "-s", "game.gd", "--", "wait"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8")
        try:
            deadline = time.time() + 30
            while not (project / "started").exists() and time.time() < deadline:
                time.sleep(0.05)
            code, output = update(project)
            (project / "updated").touch()
            played = game.communicate(timeout=30)[0]
        finally:
            game.kill()
        check("updates", code == 0 and "Updated xeno from 0.2.0 to 0.10.0" in output, output)
        check("the folder is that of the new release", installed(project) == new, output)
        check("shows what changed since", "- Newest, with a link." in output and "In between" in output and "Installed already" not in output, output)
        check("a game that was running goes on", "xeno works" in played, played)

        for _ in range(2):
            godot(project, "--import")
        code, output = godot(project, "-s", "game.gd")
        check("xeno works after the update", "xeno works" in output, output)
        code, output = update(project)
        check("does nothing if there is nothing newer", code == 0 and "0.10.0 is the newest version" in output, output)
        check("leaves nothing behind", not (project / ".godot/xeno_update").exists())


main()
