"""Small helpers shared by the core (server.py) and every platform module."""
import os
import shlex
import subprocess
from pathlib import Path

HOME = Path.home()


def run(cmd, timeout=1800, cwd=None):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, stdin=subprocess.DEVNULL,
                           timeout=timeout, cwd=cwd)
        return p.returncode, p.stdout, p.stderr
    except FileNotFoundError:
        return 127, "", f"{cmd[0]} not found"
    except subprocess.TimeoutExpired:
        return 124, "", "timed out"


def du(paths):
    """Total size in bytes (one du call, so it's fast)."""
    paths = [str(p) for p in paths if os.path.lexists(p)]
    if not paths:
        return 0
    out = run(["du", "-skx", *paths])[1]
    return sum(int(line.split("\t")[0]) for line in out.splitlines() if line[:1].isdigit()) * 1024


def cmd(*argv, cwd=None):
    show = shlex.join(argv)
    return {"argv": list(argv), "cwd": cwd, "show": f"cd {shlex.quote(cwd)} && {show}" if cwd else show}


def item(id, name, source, desc, paths=(), cmds=(), pre=(), how="delete", size=None, action=None):
    """One row in the list. how: "delete" (gone for good) or "trash"."""
    paths = [str(p) for p in paths]
    if action is None:
        action = ("Moves these to the Trash" if how == "trash" else "Deletes these for good") if paths else ""
    return {"id": id, "name": name, "source": source, "desc": desc, "paths": paths, "cmds": list(cmds),
            "pre": list(pre), "how": how, "action": action, "size": du(paths) if size is None else size}


def children(d, keep=lambda p: True):
    try:
        return sorted(p for p in Path(d).iterdir() if keep(p))
    except OSError:
        return []


def glob(base, *patterns):
    return sorted({p for pat in patterns for p in Path(base).glob(pat)})
