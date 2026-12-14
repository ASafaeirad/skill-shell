#!/usr/bin/env python3
"""Disk Cleaner backend for the DiskCleaner service.

    cleaner.py scan                 one JSON document: disk usage and every category found
    cleaner.py clean ID...          clean the user categories among ID, one JSON line each
    cleaner.py clean-root ID...     clean the system categories among ID (run through pkexec)

Sizes are bytes actually allocated on disk. A category that is absent or empty
on this machine is left out of the scan. Every cleaner recomputes what it deletes
itself, so the IDs are the only input taken from the caller.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import unquote

HOME = Path.home()
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache")
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")

PACMAN_CACHE = Path("/var/cache/pacman/pkg")
COREDUMPS = Path("/var/lib/systemd/coredump")
JOURNAL = Path("/var/log/journal")
JOURNAL_KEEP = 200 * 1024 * 1024
PACMAN_KEEP = 3
ITEM_LIMIT = 6

ROOT_IDS = {"pacman", "coredumps", "journal", "orphans"}


# ---------------------------------------------------------------- helpers

def run(cmd, timeout=120):
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return out.stdout if out.returncode == 0 else None


def tool(name):
    return shutil.which(name) is not None


def usage(path):
    """Allocated bytes under path, without following symlinks or leaving its filesystem."""
    try:
        st = os.lstat(path)
    except OSError:
        return 0
    total = st.st_blocks * 512
    if not os.path.isdir(path) or os.path.islink(path):
        return total
    dev = st.st_dev
    stack = [str(path)]
    while stack:
        current = stack.pop()
        try:
            with os.scandir(current) as entries:
                for entry in entries:
                    try:
                        est = entry.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    total += est.st_blocks * 512
                    if entry.is_dir(follow_symlinks=False) and est.st_dev == dev:
                        stack.append(entry.path)
        except OSError:
            continue
    return total


def children(path):
    try:
        return sorted(Path(path).iterdir())
    except OSError:
        return []


def count_files(path):
    n = 0
    for _, _, files in os.walk(path):
        n += len(files)
    return n


def day(ts):
    return time.strftime("%b %-d", time.localtime(ts))


def tilde(path):
    path = str(path)
    home = str(HOME)
    return "~" + path[len(home):] if path == home or path.startswith(home + "/") else path


def plural(n, word):
    return f"{n:,} {word}{'' if n == 1 else 's'}"


def docker_size(text):
    """Docker's human sizes ("41.66GB", "299kB") to bytes. Docker uses powers of 1000."""
    m = re.match(r"\s*([\d.]+)\s*([kMGTP]?B)", text or "")
    if not m:
        return 0
    scale = {"B": 1, "kB": 1e3, "MB": 1e6, "GB": 1e9, "TB": 1e12, "PB": 1e15}[m.group(2)]
    return int(float(m.group(1)) * scale)


def category(cid, items, size=None, count=0, unit="items", more_label=""):
    """items: [(name, meta, bytes)], largest first; the rest fold into a "more" line."""
    items = sorted(items, key=lambda it: it[2], reverse=True)
    total = size if size is not None else sum(it[2] for it in items)
    if total <= 0:
        return None
    shown = items[:ITEM_LIMIT]
    rest = items[ITEM_LIMIT:]
    result = {
        "id": cid,
        "size": total,
        "count": count or len(items),
        "unit": unit,
        "items": [{"name": n, "meta": m, "size": s} for n, m, s in shown],
    }
    if rest:
        result["more"] = {"label": more_label or f"{len(rest):,} more", "size": sum(it[2] for it in rest)}
    return result


# ---------------------------------------------------------------- AUR build folders

def aur_dirs():
    return [d for d in (CACHE / "paru/clone", CACHE / "yay") if d.is_dir()]


def scan_aur():
    items = []
    for base in aur_dirs():
        for folder in children(base):
            if folder.is_dir() and not folder.is_symlink():
                items.append((folder.name, f"last built {day(folder.stat().st_mtime)}", usage(folder)))
    n = len(items)
    return category("aur", items, unit="folders", more_label=f"{max(0, n - ITEM_LIMIT):,} more folders")


def clean_aur():
    for base in aur_dirs():
        for folder in children(base):
            if folder.is_dir() and not folder.is_symlink():
                shutil.rmtree(folder, ignore_errors=True)


# ---------------------------------------------------------------- pacman package cache

PKG_RE = re.compile(r"^(?P<name>.+)-(?P<ver>[^-]+-[^-]+)-(?P<arch>[^-]+)\.pkg\.tar(\.[a-z0-9]+)?$")


def pacman_removable():
    """Cached package files paccache -rk3 -ruk0 would remove: all but the 3 newest
    versions of each installed package, and every version of an uninstalled one."""
    installed = {}
    out = run(["pacman", "-Q"]) or ""
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 2:
            installed[parts[0]] = parts[1]
    if not installed or not PACMAN_CACHE.is_dir():
        return {}
    by_pkg = {}
    for f in children(PACMAN_CACHE):
        m = PKG_RE.match(f.name)
        if not m or not f.is_file():
            continue
        by_pkg.setdefault(m.group("name"), []).append((f, m.group("ver")))
    removable = {}
    for name, files in by_pkg.items():
        if name in installed:
            current = installed[name]
            files.sort(key=lambda fv: (fv[1] == current, fv[0].stat().st_mtime), reverse=True)
            drop = files[PACMAN_KEEP:]
        else:
            drop = files
        if drop:
            removable[name] = (name in installed, drop)
    return removable


def scan_pacman():
    items = []
    nfiles = 0
    for name, (still_installed, drop) in pacman_removable().items():
        size = 0
        for f, _ in drop:
            size += usage(f)
            sig = f.with_name(f.name + ".sig")
            if sig.exists():
                size += usage(sig)
        nfiles += len(drop)
        if still_installed:
            vers = [v for _, v in drop]
            meta = ", ".join(vers) if len(vers) <= 3 else plural(len(vers), "old version")
        else:
            meta = "no longer installed"
        items.append((name, meta, size))
    rest = max(0, len(items) - ITEM_LIMIT)
    return category("pacman", items, count=nfiles, unit="package files",
                    more_label=f"{rest:,} more packages")


def clean_pacman():
    for _, (_, drop) in pacman_removable().items():
        for f, _ in drop:
            for path in (f, f.with_name(f.name + ".sig")):
                try:
                    path.unlink()
                except FileNotFoundError:
                    pass


# ---------------------------------------------------------------- crash dumps

def coredump_files():
    return [f for f in children(COREDUMPS) if f.name.startswith("core.") and f.is_file() and not f.is_symlink()]


def scan_coredumps():
    items = []
    for f in coredump_files():
        parts = f.name.split(".")
        comm = unquote(parts[1]) if len(parts) > 1 else f.name
        try:
            ts = int(parts[5]) / 1e6
        except (IndexError, ValueError):
            ts = f.stat().st_mtime
        items.append((comm, f"crashed {day(ts)}, {time.strftime('%H:%M', time.localtime(ts))}", usage(f)))
    return category("coredumps", items, unit="crash dumps",
                    more_label=f"{max(0, len(items) - ITEM_LIMIT):,} more crash dumps")


def clean_coredumps():
    for f in coredump_files():
        try:
            f.unlink()
        except FileNotFoundError:
            pass


# ---------------------------------------------------------------- systemd journal

def scan_journal():
    if not JOURNAL.is_dir():
        return None
    total = usage(JOURNAL)
    excess = total - JOURNAL_KEEP
    if excess <= 0:
        return None
    files = sum(1 for _ in JOURNAL.rglob("*.journal*"))
    return category("journal", [("journal", f"{plural(files, 'file')}, keeps the newest 200 MiB", excess)],
                    unit="log files")


def clean_journal():
    subprocess.run(["journalctl", "--vacuum-size=200M"], capture_output=True, check=True)


# ---------------------------------------------------------------- orphaned packages

def scan_orphans():
    names = (run(["pacman", "-Qdtq"]) or "").split()
    if not names:
        return None
    out = run(["pacman", "-Qi", *names]) or ""
    items = []
    name = version = None
    units = {"B": 1, "KiB": 1024, "MiB": 1024 ** 2, "GiB": 1024 ** 3}
    for line in out.splitlines():
        key, _, value = line.partition(":")
        key, value = key.strip(), value.strip()
        if key == "Name":
            name = value
        elif key == "Version":
            version = value
        elif key == "Installed Size" and name:
            num, _, unit = value.partition(" ")
            try:
                size = int(float(num) * units.get(unit, 1))
            except ValueError:
                size = 0
            items.append((name, version or "", size))
    return category("orphans", items, unit="packages",
                    more_label=f"{max(0, len(items) - ITEM_LIMIT):,} more packages")


def clean_orphans():
    names = (run(["pacman", "-Qdtq"]) or "").split()
    if names:
        subprocess.run(["pacman", "-Rns", "--noconfirm", *names], capture_output=True, check=True)


# ---------------------------------------------------------------- Docker

def docker_df():
    if not tool("docker"):
        return None
    out = run(["docker", "system", "df", "-v", "--format", "{{json .}}"], timeout=60)
    if not out:
        return None
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        return None


def scan_docker_build(df):
    if not df:
        return None
    entries = [e for e in df.get("BuildCache") or [] if e.get("InUse") != "true"]
    # Shared layers also belong to images, so pruning the cache does not free them.
    size = sum(docker_size(e.get("Size")) for e in entries if e.get("Shared") != "true")
    if not entries:
        return None
    return category("docker-build", [(f"{len(entries):,} cache {'entry' if len(entries) == 1 else 'entries'}",
                                      "build layers no image is using", size)], unit="cache entries",
                    count=len(entries))


def scan_docker_images(df):
    if not df:
        return None
    items = []
    for img in df.get("Images") or []:
        if str(img.get("Containers")) != "0":
            continue
        repo, tag = img.get("Repository", "<none>"), img.get("Tag", "<none>")
        name = f"{repo}:{tag}" if repo != "<none>" else img.get("ID", "")[7:19]
        items.append((name, f"unused · created {img.get('CreatedSince', '')}", docker_size(img.get("UniqueSize"))))
    return category("docker-images", items, unit="images",
                    more_label=f"{max(0, len(items) - ITEM_LIMIT):,} more images")


def clean_docker_build():
    subprocess.run(["docker", "builder", "prune", "-af"], capture_output=True, check=True)


def clean_docker_images():
    subprocess.run(["docker", "image", "prune", "-af"], capture_output=True, check=True)


# ---------------------------------------------------------------- developer caches

def pnpm_store():
    if not tool("pnpm"):
        return None
    out = run(["pnpm", "store", "path"], timeout=20)
    path = Path(out.strip()) if out else None
    return path if path and path.is_dir() else None


def scan_pnpm():
    store = pnpm_store()
    if not store:
        return None
    return category("pnpm", [(tilde(store), "prune keeps every package a project still uses; frees at most this",
                              usage(store))], unit="stores")


def clean_pnpm():
    subprocess.run(["pnpm", "store", "prune"], capture_output=True, check=True)


def npm_cache():
    path = HOME / ".npm/_cacache"
    return path if path.is_dir() else None


def scan_npm():
    path = npm_cache()
    if not path:
        return None
    return category("npm", [(f"_cacache/{d.name}", "downloaded tarballs" if d.name.startswith("content")
                             else "cache data", usage(d)) for d in children(path) if d.is_dir()], unit="folders")


def clean_npm():
    path = npm_cache()
    if path:
        for d in children(path):
            shutil.rmtree(d, ignore_errors=True) if d.is_dir() else d.unlink(missing_ok=True)


def go_cache():
    if not tool("go"):
        return None
    out = run(["go", "env", "GOCACHE"], timeout=20)
    path = Path(out.strip()) if out and out.strip() else None
    return path if path and path.is_dir() else None


def scan_go():
    path = go_cache()
    if not path:
        return None
    return category("go-build", [("go-build", tilde(path), usage(path))], unit="caches")


def clean_go():
    subprocess.run(["go", "clean", "-cache"], capture_output=True, check=True)


# ---------------------------------------------------------------- files

def trash_dirs():
    base = DATA / "Trash"
    return base / "files", base / "info"


def scan_trash():
    files, info = trash_dirs()
    items = []
    for entry in children(files):
        meta = "in the Trash"
        trashinfo = info / (entry.name + ".trashinfo")
        try:
            text = trashinfo.read_text(errors="replace")
            origin = re.search(r"^Path=(.*)$", text, re.M)
            when = re.search(r"^DeletionDate=(\d{4}-\d\d-\d\dT[\d:]+)", text, re.M)
            parts = []
            if origin:
                parts.append("from " + tilde(Path(unquote(origin.group(1))).parent))
            if when:
                parts.append("deleted " + day(time.mktime(time.strptime(when.group(1), "%Y-%m-%dT%H:%M:%S"))))
            meta = " · ".join(parts) or meta
        except (OSError, ValueError):
            pass
        items.append((entry.name, meta, usage(entry) + (usage(trashinfo) if trashinfo.exists() else 0)))
    return category("trash", items, unit="items", more_label=f"{max(0, len(items) - ITEM_LIMIT):,} more items")


def clean_trash():
    if tool("gio") and subprocess.run(["gio", "trash", "--empty"], capture_output=True).returncode == 0:
        return
    for d in trash_dirs():
        for entry in children(d):
            shutil.rmtree(entry, ignore_errors=True) if entry.is_dir() and not entry.is_symlink() \
                else entry.unlink(missing_ok=True)


def thumbnail_dir():
    path = CACHE / "thumbnails"
    return path if path.is_dir() else None


def scan_thumbnails():
    path = thumbnail_dir()
    if not path:
        return None
    return category("thumbnails", [(f"{d.name}/", plural(count_files(d), "thumbnail"), usage(d))
                                   for d in children(path) if d.is_dir()], unit="folders")


def clean_thumbnails():
    path = thumbnail_dir()
    if path:
        for d in children(path):
            shutil.rmtree(d, ignore_errors=True) if d.is_dir() and not d.is_symlink() else d.unlink(missing_ok=True)


def firefox_caches():
    return [p for p in (CACHE / "mozilla/firefox").glob("*/cache2") if p.is_dir() and not p.is_symlink()]


def scan_firefox():
    return category("firefox", [("cache2", f"{p.parent.name.split('.', 1)[-1]} profile", usage(p))
                                for p in firefox_caches()], unit="profiles")


def clean_firefox():
    for p in firefox_caches():
        shutil.rmtree(p, ignore_errors=True)


# ---------------------------------------------------------------- commands

CLEANERS = {
    "aur": clean_aur, "pacman": clean_pacman, "coredumps": clean_coredumps, "journal": clean_journal,
    "thumbnails": clean_thumbnails, "docker-build": clean_docker_build, "docker-images": clean_docker_images,
    "pnpm": clean_pnpm, "npm": clean_npm, "go-build": clean_go, "firefox": clean_firefox,
    "trash": clean_trash, "orphans": clean_orphans,
}


def disk():
    st = os.statvfs("/")
    total = st.f_blocks * st.f_frsize
    free = st.f_bavail * st.f_frsize
    return {"used": total - free, "total": total}


def scan():
    with ThreadPoolExecutor(max_workers=6) as pool:
        df = pool.submit(docker_df)
        jobs = [pool.submit(f) for f in (scan_aur, scan_pacman, scan_coredumps, scan_journal, scan_orphans,
                                         scan_pnpm, scan_npm, scan_go, scan_trash, scan_thumbnails, scan_firefox)]
        dfv = df.result()
        jobs += [pool.submit(scan_docker_build, dfv), pool.submit(scan_docker_images, dfv)]
        categories = []
        for job in jobs:
            try:
                result = job.result()
            except Exception as error:  # one broken source must not hide the rest
                print(f"scan failed: {error!r}", file=sys.stderr)
                continue
            if result:
                result["root"] = result["id"] in ROOT_IDS
                categories.append(result)
    print(json.dumps({"disk": disk(), "categories": categories}))


def clean(ids, root):
    failed = False
    for cid in ids:
        if cid not in CLEANERS or (cid in ROOT_IDS) != root:
            continue
        try:
            CLEANERS[cid]()
            ok = True
        except Exception as error:
            print(f"clean {cid} failed: {error!r}", file=sys.stderr)
            ok = False
            failed = True
        print(json.dumps({"id": cid, "ok": ok}), flush=True)
    if failed:
        sys.exit(1)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    command, ids = sys.argv[1], sys.argv[2:]
    if command == "scan":
        scan()
    elif command == "clean":
        clean(ids, root=False)
    elif command == "clean-root":
        if os.geteuid() != 0:
            sys.exit("clean-root must run as root")
        clean(ids, root=True)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
