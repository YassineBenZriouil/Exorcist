#!/usr/bin/env python3
"""Exorcist backend: one list of everything you can uninstall or clean, and the code that removes it.

Layout:
  server.py           the core, same on every OS: HTTP API, settings, projects, unused images, removing
  util.py             small shared helpers
  platforms/<os>.py   what to scan on that OS and how to trash things (see platforms/macos.py for the contract)
  ui/                 the page, shared by every OS
  apps/<os>/          the native app that opens the page

The cleaning rules are a port of ~/scripts/clean/clean.sh (that script is kept unchanged).
Run standalone: python3 server.py   then open http://127.0.0.1:8765
Exorcist.app runs it with --port 0 and reads the URL from the EXORCIST_URL= line.
"""
import json
import os
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse, parse_qs

from util import HOME, run, cmd, item, children

if sys.platform == "darwin":
    from platforms import macos as osx
else:
    sys.exit(f"Exorcist doesn't support {sys.platform} yet.")

PORT = 8765  # replaced by the real port once bound
UI = Path(__file__).resolve().parent / "ui"
# Only the page we serve knows this token, so other websites can't call the API.
TOKEN = secrets.token_urlsafe(32)
VENDOR = {"tailwind.js": "text/javascript"}
# The projects folder lives in ~/.cleanpc_config so the old clean script keeps using the same one.
PROJECTS_CONFIG = HOME / ".cleanpc_config"
DEFAULT_SETTINGS = {"never_touch": ["codepush-cli-v1"], "leftover_min_mb": 1, "hidden": {}}
PROJECT_MARKERS = ["package.json", "android/build.gradle", "android/settings.gradle", "ios/Podfile",
                   "pubspec.yaml", "Cargo.toml"]
PROJECT_JUNK = ["node_modules", "android/app/build", "android/build", "android/.gradle", "android/.cxx",
                "ios/build", "ios/Pods", "ios/DerivedData"]
IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".bmp", ".heic", ".avif"}
IMAGE_SKIP_DIRS = {"node_modules", ".git", "Pods", "build", ".gradle", "ios", "android", ".next", "dist", ".expo"}


# ── Settings ─────────────────────────────────────────────────
def load_settings():
    try:
        saved = json.loads(osx.SETTINGS_FILE.read_text())
    except (OSError, ValueError):
        saved = {}
    s = {k: saved.get(k, v) for k, v in DEFAULT_SETTINGS.items()}
    try:
        s["projects_dir"] = PROJECTS_CONFIG.read_text().strip()
    except OSError:
        s["projects_dir"] = ""
    return s


def save_settings(body):
    s = load_settings()
    if "projects_dir" in body:
        d = Path(os.path.expanduser(str(body["projects_dir"]).strip())).resolve()
        if not d.is_dir():
            raise ValueError("That folder doesn't exist.")
        if str(d) in osx.TOO_BROAD:
            raise ValueError("That folder is too broad to use as a projects folder.")
        PROJECTS_CONFIG.write_text(f"{d}\n")
    if "never_touch" in body:
        s["never_touch"] = [str(x) for x in body["never_touch"]]
    if "leftover_min_mb" in body:
        s["leftover_min_mb"] = max(0, min(100_000, int(body["leftover_min_mb"])))
    if "hidden" in body:
        s["hidden"] = {str(k): str(v) for k, v in dict(body["hidden"]).items()}
    osx.SETTINGS_FILE.parent.mkdir(parents=True, exist_ok=True)
    osx.SETTINGS_FILE.write_text(json.dumps({k: s[k] for k in DEFAULT_SETTINGS}, indent=2))
    return load_settings()


# ── Projects ─────────────────────────────────────────────────
def all_projects(settings):
    root = Path(settings["projects_dir"] or "/nonexistent")
    if not root.is_dir() or str(root.resolve()) in osx.TOO_BROAD:
        return []
    return [p for p in children(root, lambda p: p.is_dir() and not p.name.startswith("."))
            if any((p / m).exists() for m in PROJECT_MARKERS)]


def projects(settings):
    never = set(settings["never_touch"])
    return [p for p in all_projects(settings) if p.name not in never]


def project_items(settings):
    items = []
    for p in projects(settings):
        junk = [p / j for j in PROJECT_JUNK if (p / j).exists()]
        if not junk:
            continue
        cmds = [cmd("pod", "deintegrate", cwd=str(p / "ios"))] \
            if (p / "ios/Podfile").exists() and (p / "ios/Pods").exists() and shutil.which("pod") else []
        items.append(item(f"project:{p}", p.name, "Project builds",
                          "node_modules, Pods and build folders. Restore with npm install / pod install.",
                          paths=junk, cmds=cmds))
    return items


def image_items(settings):
    if not shutil.which("rg"):
        return []
    items = []
    for p in projects(settings):
        images, img_dirs = [], set()
        for dirpath, dirnames, files in os.walk(p):
            dirnames[:] = [d for d in dirnames if d not in IMAGE_SKIP_DIRS]
            found = [Path(dirpath) / f for f in files if Path(f).suffix.lower() in IMAGE_EXTS]
            if len(found) >= 3:  # an image folder, same rule as the old script
                images += found
                img_dirs.add(Path(dirpath))
        if not images:
            continue
        # React Native loads logo@2x.png when the code says logo.png, so search for both names.
        keys = {img: {img.name, re.sub(r"@\d(\.\d+)?x(?=\.[^.]+$)", "", img.name)} for img in images}
        globs = ["--glob=!node_modules", "--glob=!ios/Pods", "--glob=!ios/build", "--glob=!android/build",
                 "--glob=!android/app/build", "--glob=!android/.gradle", "--glob=!.git", "--glob=!*.lock",
                 "--glob=!package-lock.json", "--glob=!yarn.lock"]
        globs += [f"--glob=!{d.relative_to(p)}/**" for d in img_dirs if d != p]
        patterns = "\n".join(sorted({k for ks in keys.values() for k in ks}))
        out = subprocess.run(["rg", "-o", "-F", "--no-filename", "--no-line-number", *globs, "-f", "-", str(p)],
                             input=patterns, capture_output=True, text=True).stdout
        used = set(out.split("\n"))
        unused = [img for img, ks in keys.items() if not ks & used]
        if unused:
            items.append(item(f"images:{p}", f"{p.name}: {len(unused)} unused images", "Unused images",
                              "Images no file in the project mentions by name.", paths=sorted(unused), how="trash"))
    return items


GROUPS = {**osx.GROUPS, "projects": ("Project builds", project_items), "images": ("Unused images", image_items)}
SEEN = {}  # id -> item, from the last scan; only these can be removed


# ── Removing ─────────────────────────────────────────────────
def is_safe(path):
    p = str(path)
    if not p.startswith("/") or ".." in p.split("/"):
        return False
    absolute = os.path.join(os.path.realpath(os.path.dirname(p)), os.path.basename(p))
    return absolute not in osx.PROTECTED_PATHS and p not in osx.PROTECTED_PATHS


def delete(paths):
    errors = []
    for p in paths:
        if not is_safe(p):
            errors.append(f"{p}: refused, protected folder")
            continue
        if os.path.isdir(p) and not os.path.islink(p):
            shutil.rmtree(p, ignore_errors=True)
        else:
            try:
                os.unlink(p)
            except OSError:
                pass
        if os.path.lexists(p):
            errors.append(f"{p}: in use or no permission")
    return errors


def remove(item_id):
    it = SEEN.get(item_id)
    if not it:
        return False, "Not found. Refresh and try again."
    reason = osx.blocked(item_id)
    if reason:
        return False, reason
    log, ok = [], True
    for c in it["pre"]:
        run(c["argv"], cwd=c["cwd"])  # best effort, like stopping daemons
    for c in it["cmds"]:
        code, out, err = run(c["argv"], cwd=c["cwd"])
        ok &= code == 0
        log.append(f"$ {c['show']}\n{(out + err).strip()[-1500:]}".strip())
    paths = [p for p in it["paths"] if os.path.lexists(p)]
    if paths:
        errors = osx.trash(paths) if it["how"] == "trash" else delete(paths)
        done = len(paths) - len(errors)
        log.append(f"{'Moved to Trash' if it['how'] == 'trash' else 'Deleted'}: {done} of {len(paths)}")
        if errors:
            ok = False
            log.append("Couldn't remove:\n" + "\n".join(errors))
    if ok:
        SEEN.pop(item_id, None)
    return ok, "\n\n".join(log)


JOBS, JOBS_LOCK = {}, threading.Condition()


def start_job(item_id):
    with JOBS_LOCK:
        if JOBS.get(item_id, {}).get("done") is False:
            return
        JOBS[item_id] = {"done": False}

    def work():
        try:
            ok, log = remove(item_id)
        except Exception as e:  # never leave the page waiting forever
            ok, log = False, f"Error: {e}"
        with JOBS_LOCK:
            JOBS[item_id] = {"done": True, "ok": ok, "log": log}
            JOBS_LOCK.notify_all()
    threading.Thread(target=work, daemon=True).start()


def job_status(item_id):
    with JOBS_LOCK:
        JOBS_LOCK.wait_for(lambda: JOBS.get(item_id, {}).get("done", True), timeout=20)
        return JOBS.get(item_id, {"done": True, "ok": False, "log": "Unknown job"})


# ── HTTP ─────────────────────────────────────────────────────
class Handler(BaseHTTPRequestHandler):
    def send(self, code, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def allowed(self, need_token=True):
        # Host check blocks DNS-rebinding; token blocks other sites calling the API.
        if self.headers.get("Host") not in {f"127.0.0.1:{PORT}", f"localhost:{PORT}"}:
            return False
        return not need_token or secrets.compare_digest(self.headers.get("X-Token", ""), TOKEN)

    def do_GET(self):
        url = urlparse(self.path)
        q = parse_qs(url.query)
        if url.path == "/" and self.allowed(need_token=False):
            html = (UI / "index.html").read_text().replace("__TOKEN__", TOKEN)
            return self.send(200, html.encode(), "text/html; charset=utf-8")
        name = url.path.removeprefix("/vendor/")
        if name in VENDOR and self.allowed(need_token=False):
            return self.send(200, (UI / "vendor" / name).read_bytes(), VENDOR[name])
        if url.path == "/api/groups" and self.allowed():
            return self.send(200, [{"key": k, "label": label} for k, (label, _) in GROUPS.items()])
        if url.path == "/api/items" and self.allowed() and q.get("group", [""])[0] in GROUPS:
            settings = load_settings()
            items = [i for i in GROUPS[q["group"][0]][1](settings) if i["id"] not in settings["hidden"]]
            SEEN.update((i["id"], i) for i in items)
            return self.send(200, items)
        if url.path == "/api/remove" and self.allowed():
            return self.send(200, job_status(q.get("id", [""])[0]))
        if url.path == "/api/settings" and self.allowed():
            s = load_settings()
            return self.send(200, {**s, "project_names": [p.name for p in all_projects(s)]})
        self.send(404, {"error": "not found"})

    def do_POST(self):
        if self.path not in {"/api/remove", "/api/settings"} or not self.allowed():
            return self.send(403, {"error": "forbidden"})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
            if self.path == "/api/settings":
                return self.send(200, {"ok": True, **save_settings(body)})
            start_job(str(body["id"]))
        except ValueError as e:  # bad JSON or a rejected setting
            return self.send(400, {"error": str(e)})
        except (KeyError, TypeError):
            return self.send(400, {"error": "bad request"})
        self.send(200, {"started": True})

    def log_message(self, *args):
        pass


def exit_with_parent():
    # If the native app dies without cleaning up, don't leave the server running.
    parent = os.getppid()
    while os.getppid() == parent:
        time.sleep(2)
    os._exit(0)


if __name__ == "__main__":
    if "--check" in sys.argv:  # self-check: scans everything, removes nothing
        settings = load_settings()
        with ThreadPoolExecutor() as pool:
            results = dict(zip(GROUPS, pool.map(lambda g: g[1](settings), GROUPS.values())))
        for g, items in results.items():
            print(f"{g:10} {len(items):3} items  {sum(i['size'] for i in items) / 1e9:6.1f} GB")
        assert results["installed"] and not is_safe(str(HOME)) and not is_safe("/Applications")
        assert not is_safe(f"{HOME}/../{HOME.name}") and is_safe(f"{HOME}/Library/Caches/foo")
        assert all(i["source"] for items in results.values() for i in items)
        assert remove("app:/System/Applications/Calculator.app")[0] is False
        print("ok")
        sys.exit()
    port = int(sys.argv[sys.argv.index("--port") + 1]) if "--port" in sys.argv else PORT
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    PORT = server.server_address[1]
    print(f"EXORCIST_URL=http://127.0.0.1:{PORT}/", flush=True)
    if "--port" in sys.argv:
        threading.Thread(target=exit_with_parent, daemon=True).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
