"""Everything Exorcist knows about macOS: what's installed, which caches exist, app leftovers, the Trash.

A platform module provides:
  GROUPS            {key: (label, scan(settings) -> [item])}, shown in this order
  PROTECTED_PATHS   paths that must never be deleted
  TOO_BROAD         folders refused as a projects folder
  SETTINGS_FILE     where Exorcist's settings are saved
  trash(paths)      move to the Trash/Recycle Bin, return a list of error strings
  blocked(item_id)  a reason the item can't be removed right now, or None
"""
import json
import os
import plistlib
import re
import shutil
from pathlib import Path

from util import HOME, run, du, cmd, item, children, glob

LIB = HOME / "Library"
APP_DIRS = [Path("/Applications"), HOME / "Applications"]
LIB_DIRS = ["Application Support", "Caches", "Preferences", "Containers", "Group Containers",
            "Saved Application State", "Logs", "HTTPStorages", "WebKit", "LaunchAgents", "Cookies"]
NPM_CORE = {"npm", "corepack"}  # removing these breaks npm itself
SETTINGS_FILE = LIB / "Application Support/Exorcist/settings.json"
TOO_BROAD = {"/", str(HOME), "/Users", "/Applications", "/System", "/Library"}

# ── Safety rules carried over from clean.sh ──────────────────
PROTECTED_PATHS = {str(p) for p in [
    "/", "/Users", "/System", "/Library", "/Applications", "/private", "/etc", "/var", "/usr", "/bin",
    "/sbin", "/opt", "/tmp", HOME, HOME / "Documents", HOME / "Desktop", HOME / "Downloads", LIB,
    HOME / ".ssh", HOME / ".gnupg", HOME / ".aws", HOME / ".config", HOME / ".gradle",
    HOME / ".gradle/wrapper", HOME / ".android", HOME / ".m2", HOME / ".npm", HOME / ".cocoapods",
    LIB / "Developer/Xcode"]}
# Inside ~/Library/Caches, never touch these (data-loss risk or non-cache state).
PROTECTED_CACHE_PREFIXES = [
    "com.apple.keychainaccess", "com.apple.iCloudHelper", "com.apple.bird", "com.apple.cloudd",
    "com.apple.Mail", "com.apple.mail", "com.apple.MobileSync", "com.apple.AddressBook", "com.apple.Notes",
    "com.apple.Photos", "com.apple.PhotoBoothApp", "com.apple.Music", "com.apple.Safari", "com.apple.WebKit",
    "com.apple.Messages", "com.apple.imessage", "com.apple.passd", "com.apple.akd",
    "com.apple.identityservicesd", "com.apple.appleaccount", "com.apple.AppleAccountService", "1Password",
    "com.1password", "com.agilebits", "com.bitwarden", "Bitwarden", "Backups", "Backup", "License",
    "Licenses", "Credentials"]
# Oldest supported React Native = 0.65; NDK / build-tools versions its templates use.
KEEP_NDK = {"21.4.7075529", "23.1.7779620", "25.1.8937393", "26.1.10909125", "27.1.12297006"}
KEEP_BUILD_TOOLS = {"30.0.2", "31.0.0", "33.0.0", "34.0.0"}
ANDROID_SDK = Path(os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
                   or LIB / "Android/sdk")
ORPHAN_WHITELIST = {w.lower() for w in [
    "com.apple", "AddressBook", "Accounts", "AppStore", "AquaTerm", "Assistant", "Autosave Information",
    "CallHistoryDB", "CallHistoryTransactions", "CloudDocs", "ClassKit", "CrashReporter", "FaceTime",
    "FileProvider", "Fonts", "Group Containers", "Icons", "Knowledge", "MobileSync", "Notes", "SyncServices",
    "Safari", "Screen Time", "SharedFileList", "Sharing", "Spotlight", "Suggestions", "com.apple.TCC",
    "iCloud", "icdd", "Keychains", "Mail", "Messages", "zsh", "bash", "fish", "nano", "vim", "neovim",
    "tmux", "git", "gh", "op", "node", "npm", "npmrc", "nvm", "fnm", "pnpm", "yarn", "bun", "deno", "pip",
    "pip3", "pipx", "pyenv", "poetry", "uv", "Homebrew", "brew", "rbenv", "rvm", "gem", "bundler", "cargo",
    "rustup", "go", "golang", "java", "jenv", "sdkman", "composer", "php", "ruby", "python", "python3",
    "dotnet", "nuget", "maven", "gradle", "cocoapods", "pod", "fastlane", "watchman", "flutter", "dart",
    "gcloud", "google-cloud-sdk", "aws", "awscli", "azure", "kubectl", "helm", "terraform", "doctl",
    "vercel", "netlify", "firebase", "supabase", "heroku", "railway", "fly", "flyctl", "ngrok", "claude",
    "claude-code", ".claude", "JetBrains", "Code", "Cursor", "Windsurf", "codeium", "vscode",
    "vscode-insiders", "Continue", "ollama", "lmstudio", "Adobe", "Microsoft", "AddressBookSourceSync",
    "ByHost", "Caches", "Containers", "Logs", "Preferences", "Application Support", "CloudKit", "Trial",
    "Keybase", "Exorcist", "local.exorcist"]}
LSREGISTER = ("/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/"
              "LaunchServices.framework/Support/lsregister")


# ── Installed software ───────────────────────────────────────
def installed_items(settings):
    items, cask_apps = [], set()
    if shutil.which("brew"):
        code, out, _ = run(["brew", "info", "--json=v2", "--installed"])
        data = json.loads(out) if code == 0 else {"formulae": [], "casks": []}
        leaves = set(run(["brew", "leaves"])[1].split())
        cellar = Path(run(["brew", "--cellar"])[1].strip() or "/opt/homebrew/Cellar")
        for f in data["formulae"]:
            if f["name"] not in leaves:
                continue  # a dependency of something else
            items.append(item(f"formula:{f['name']}", f["name"], "Homebrew", f.get("desc") or "",
                              cmds=[cmd("brew", "uninstall", f["name"])], size=du([cellar / f["name"]])))
        for c in data["casks"]:
            apps = [x for a in c.get("artifacts", []) if isinstance(a, dict) and "app" in a
                    for x in a["app"] if isinstance(x, str)]
            cask_apps.update(apps)
            items.append(item(f"cask:{c['token']}", c["name"][0] if c.get("name") else c["token"],
                              "Homebrew Cask", c.get("desc") or "",
                              cmds=[cmd("brew", "uninstall", "--cask", "--zap", c["token"])],
                              size=du([Path("/Applications") / a for a in apps]),
                              action="Uninstalls the app and its leftover files"))
    if shutil.which("npm"):
        out = run(["npm", "ls", "-g", "--depth=0", "--json"])[1]
        root = Path(run(["npm", "root", "-g"])[1].strip() or "/nonexistent")
        try:
            deps = json.loads(out).get("dependencies", {})
        except ValueError:
            deps = {}
        items += [item(f"npm:{n}", n, "npm (global)", d.get("version", ""),
                       cmds=[cmd("npm", "uninstall", "-g", n)], size=du([root / n]))
                  for n, d in deps.items() if n not in NPM_CORE]
    for d in APP_DIRS:
        for app in sorted(d.glob("*.app")):
            if app.is_symlink() or app.name in cask_apps:
                continue  # casks are already listed under Homebrew
            try:
                info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
            except (OSError, ValueError):
                info = {}
            bid = info.get("CFBundleIdentifier", "")
            from_store = (app / "Contents/_MASReceipt").exists()
            if (bid.startswith("com.apple.") and not from_store) or bid == "local.exorcist":
                continue  # part of macOS, or Exorcist itself
            items.append(item(f"app:{app}", app.stem, "App Store" if from_store else "Manual install",
                              " · ".join(x for x in [info.get("CFBundleShortVersionString", ""), bid] if x),
                              paths=[app, *app_leftovers(bid, app.stem)], how="trash",
                              action="Moves the app and its leftover files to the Trash"))
    return items


def app_leftovers(bundle_id, name):
    bid, name = bundle_id.lower(), name.lower()
    found = []
    for d in LIB_DIRS:
        for e in children(LIB / d):
            n = e.name.lower()
            stem = n.removesuffix(".plist").removesuffix(".savedstate").removesuffix(".binarycookies")
            if (bid and bid in n) or stem == name:
                found.append(e)
    return found


# ── Caches ───────────────────────────────────────────────────
def cache_items(settings):
    has = shutil.which
    dev, sysc, heavy = "Dev caches", "System caches", "Heavy cleanup"
    x = LIB / "Developer/Xcode"
    items = [
        item("gradle", "Gradle caches", dev, "Version + dependency caches. Keeps wrapper, init.d, gradle.properties.",
             paths=glob(HOME / ".gradle", "caches/[0-9]*", "caches/modules-2", "caches/transforms-*",
                        "caches/build-cache-*", "caches/jars-*", "caches/journal-*", "caches/kotlin-dsl",
                        "daemon", "workers"),
             pre=[cmd("pkill", "-f", "GradleDaemon")] + ([cmd("gradle", "--stop")] if has("gradle") else [])),
        item("xcode-derived", "Xcode DerivedData", dev, "Rebuilt on next build.", paths=children(x / "DerivedData")),
        item("xcode-cache", "Xcode app cache", dev, "", paths=[LIB / "Caches/com.apple.dt.Xcode"]),
        item("xcode-device", "Xcode device support & simulator junk", dev,
             "DeviceSupport is re-made when you plug in a device.",
             paths=[c for plat in ["iOS", "watchOS", "tvOS", "xrOS"] for c in children(x / f"{plat} DeviceSupport")]
             + [LIB / "Developer/CoreSimulator/Caches", *children(x / "iOS Device Logs")],
             cmds=[cmd("xcrun", "simctl", "delete", "unavailable")] if has("xcrun") else []),
        item("rn-temp", "Watchman & Metro temp", dev, "React Native bundler caches.",
             paths=glob(os.environ.get("TMPDIR", "/tmp/"), "react-*", "metro-*", "haste-map-*"),
             pre=[cmd("watchman", "watch-del-all")] if has("watchman") else []),
        item("npm-cache", "npm / yarn / pnpm / bun caches", dev, "",
             paths=[HOME / ".npm/_cacache", HOME / ".npm/_npx", HOME / ".npm/_logs", LIB / "Caches/Yarn",
                    HOME / ".yarn/berry/cache", LIB / "pnpm/store", HOME / ".pnpm-store", HOME / ".bun/install/cache"],
             cmds=[c for c in [cmd("npm", "cache", "clean", "--force") if has("npm") else None,
                               cmd("yarn", "cache", "clean") if has("yarn") else None,
                               cmd("pnpm", "store", "prune") if has("pnpm") else None] if c]),
        item("pods-cache", "CocoaPods & Carthage caches", dev, "",
             paths=[LIB / "Caches/CocoaPods", LIB / "Caches/org.carthage.CarthageKit"],
             cmds=[cmd("pod", "cache", "clean", "--all")] if has("pod") else []),
        item("python-cache", "pip & uv caches", dev, "uv is often 20–60 GB.",
             paths=[LIB / "Caches/pip", HOME / ".cache/uv"],
             # claude-mem's chroma-mcp holds the uv cache lock for its whole life
             pre=[cmd("pkill", "-f", "chroma-mcp")] if has("uv") else [],
             cmds=[cmd("uv", "cache", "clean")] if has("uv") else []),
        item("swiftpm", "SwiftPM caches", dev, "",
             paths=[LIB / "Caches/org.swift.swiftpm", LIB / "org.swift.swiftpm"]),
        item("brew-cache", "Homebrew old versions & downloads", dev, "",
             paths=[run(["brew", "--cache"])[1].strip()] if has("brew") else [],
             cmds=[cmd("brew", "cleanup", "-s")] if has("brew") else []),
        item("android-studio", "Android Studio & JetBrains caches", dev, "Also Java heap dumps in your home folder.",
             paths=[HOME / ".android/build-cache", HOME / ".android/cache", *glob(LIB / "Caches/Google", "AndroidStudio*"),
                    LIB / "Caches/JetBrains", *glob(HOME, "*.hprof")]),
        item("editors", "VS Code & Cursor caches", dev, "Caches only, never settings or extensions.",
             paths=[LIB / "Application Support" / app / sub for app in ["Code", "Code - Insiders", "Cursor"]
                    for sub in ["Cache", "CachedData", "Code Cache", "GPUCache", "DawnGraphiteCache",
                                "DawnWebGPUCache", "logs"]] + [LIB / "Caches/com.microsoft.VSCode.ShipIt"]),
        item("trash", "Empty the Trash", sysc, "Everything currently in your Trash.", paths=children(HOME / ".Trash")),
        item("logs", "Logs & crash reports", sysc, "",
             paths=children(LIB / "Logs") + children(LIB / "Application Support/CrashReporter"),
             cmds=[cmd("qlmanage", "-r", "cache")] if has("qlmanage") else []),
        item("media-analysis", "Media Analysis cache", sysc, "Photos' face/scene analysis cache.",
             paths=[LIB / "Containers/com.apple.mediaanalysisd/Data"]),
        item("go-cargo", "Go & Cargo module caches", heavy, "Re-downloaded on next build.",
             paths=[HOME / ".cargo/registry/cache", HOME / ".cargo/registry/src"],
             cmds=[cmd("go", "clean", "-cache", "-modcache", "-fuzzcache")] if has("go") else []),
        item("brew-prune", "Homebrew: every cached download", heavy, "",
             cmds=[cmd("brew", "cleanup", "-s", "--prune=all")] if has("brew") else []),
        item("xcode-archives", "Xcode Archives", heavy, "Old app builds you archived for the App Store.",
             paths=children(x / "Archives")),
        item("android-emulator", "Android emulator, system images & AVDs", heavy,
             "Skipped while an emulator is running.",
             paths=[ANDROID_SDK / "emulator", ANDROID_SDK / "system-images", ANDROID_SDK / "skins", HOME / ".android/avd"]),
        item("android-sdk-old", "Old Android NDKs, build-tools & platforms", heavy,
             "Versions no React Native ≥ 0.65 template uses.", paths=old_android_sdk()),
        item("core-device", "CoreDevice service cache", heavy, "",
             paths=[LIB / "Containers/com.apple.CoreDevice.CoreDeviceService/Data/Library/Caches"]),
    ]
    if has("xcrun"):
        items.append(item("sim-all", "All iOS simulators & runtimes", heavy, "Xcode re-downloads them when needed.",
                          paths=[LIB / "Developer/CoreSimulator/Caches", x / "UserData/Previews"],
                          size=du([LIB / "Developer/CoreSimulator"]),
                          pre=[cmd("xcrun", "simctl", "shutdown", "all")],
                          cmds=[cmd("xcrun", "simctl", "delete", "all"), cmd("xcrun", "simctl", "runtime", "delete", "all")]))
    if has("docker") and run(["docker", "info"], timeout=20)[0] == 0:
        items.append(item("docker", "Docker build cache & unused images", dev, "Volumes are kept.",
                          cmds=[cmd("docker", "builder", "prune", "-af"), cmd("docker", "system", "prune", "-af")]))
    # ~/Library/Caches last, without anything another row already covers or the protected list.
    claimed = {p for i in items for p in i["paths"]}
    items.append(item("library-caches", "~/Library/Caches", sysc, "App caches. Passwords, mail, iCloud, Photos are protected.",
                      paths=children(LIB / "Caches", lambda p: str(p) not in claimed and not any(
                          p.name == pre or p.name.startswith((pre + ".", pre + "-")) for pre in PROTECTED_CACHE_PREFIXES))))
    return [i for i in items if i["size"] or i["cmds"]]


def old_android_sdk():
    def major(v):
        try:
            return int(v.split(".")[0])
        except ValueError:
            return 0
    found = [d for d in children(ANDROID_SDK / "ndk") if d.is_dir() and d.name not in KEEP_NDK and major(d.name) < 28]
    found += [ANDROID_SDK / "ndk-bundle", ANDROID_SDK / "sources"]
    found += [d for d in children(ANDROID_SDK / "build-tools") if d.is_dir() and
              ("-rc" in d.name or (d.name not in KEEP_BUILD_TOOLS and major(d.name) < 35))]
    found += [d for d in glob(ANDROID_SDK / "platforms", "android-*") if major(d.name.removeprefix("android-")) < 30
              and d.name.removeprefix("android-")[:1].isdigit()]
    return found


# ── Leftovers of apps you already removed ────────────────────
def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def orphan_inventory():
    dump = run([LSREGISTER, "-dump"])[1] if os.path.exists(LSREGISTER) else ""
    ids = {m.lower() for m in re.findall(r"^\s*identifier:\s*(.+?)\s*$", dump, re.M)}
    lpaths = [re.sub(r" \(0x[0-9a-f]*\)$", "", m) for m in re.findall(r"^\s*path:\s*(.+?)\s*$", dump, re.M)]
    names = {norm(Path(p).stem) for p in lpaths if p.endswith(".app")}
    for d in [*APP_DIRS, Path("/Applications/Utilities"), Path("/System/Applications"),
              Path("/System/Applications/Utilities")]:
        for a in d.glob("*.app"):
            names.add(norm(a.stem))
            try:
                ids.add(plistlib.loads((a / "Contents/Info.plist").read_bytes())["CFBundleIdentifier"].lower())
            except (OSError, ValueError, KeyError):
                pass
    # macOS ships thousands of headless services whose ~/Library data looks ownerless.
    sysraw = [p.name.removesuffix(".framework") for d in ["/System/Library/PrivateFrameworks", "/System/Library/Frameworks"]
              for p in children(d)]
    sysraw += [p.name for d in ["/usr/libexec", "/usr/sbin", "/usr/bin", "/sbin", "/bin"] for p in children(d)]
    sysraw += [p.name.removesuffix(".app") for p in children("/System/Library/CoreServices")]
    sysraw += [p.name.removesuffix(".plist") for d in ["/System/Library/LaunchAgents", "/System/Library/LaunchDaemons"]
               for p in children(d)]
    sysraw += [re.sub(r"\.[A-Za-z]*$", "", p.rsplit("/", 1)[-1]) for p in lpaths]
    sysraw += re.findall(r"^\s*name:\s*(.+?)\s*$", dump, re.M)
    sysraw += [m.rsplit(".", 1)[-1] for m in re.findall(r"com\.apple\.[A-Za-z0-9._-]+", dump)]
    agents = [p.name.removesuffix(".plist").lower() for d in [LIB / "LaunchAgents", "/Library/LaunchAgents",
                                                              "/Library/LaunchDaemons"] for p in children(d)]
    return ids, names, {norm(s) for s in sysraw}, agents


def orphan_has_owner(name, inv):
    ids, names, sysnames, agents = inv
    nl = name.lower().removesuffix(".plist").removesuffix(".savedstate").removesuffix(".binarycookies")
    if "." in nl:
        if nl in ids or any(i.startswith(nl + ".") for i in ids):
            return True
        parent = nl
        while "." in parent:
            parent = parent.rsplit(".", 1)[0]
            if parent in ids:
                return True
        vendor = ".".join(nl.split(".")[:2]) + "."
        if any(i.startswith(vendor) for i in ids):
            return True
    n = norm(nl)
    if len(n) < 3 or n in names or n in sysnames or any(n in a for a in agents):
        return True
    return len(n) >= 5 and (any(n in x for x in names) or any(i.endswith("." + n) for i in ids))


def orphan_whitelisted(name):
    nl = name.lower()
    if "apple" in nl or nl.startswith((".", "group.", "systemgroup.")) or nl.endswith((".lockfile", ".sock")):
        return True
    first = re.split(r"[-_. ]", name)[0]  # claude-cli-nodejs → claude, node-gyp → node
    return (nl in ORPHAN_WHITELIST or shutil.which(name) is not None
            or (len(first) >= 3 and shutil.which(first) is not None))


def agent_program_exists(plist):
    # A LaunchAgent whose program is still installed (e.g. Homebrew's watchman) is not a leftover.
    try:
        data = plistlib.loads(plist.read_bytes())
        program = data.get("Program") or data.get("ProgramArguments", [""])[0]
    except (OSError, ValueError, IndexError, AttributeError):
        return False
    return bool(program) and os.path.exists(program)


def leftover_items(settings):
    inv = orphan_inventory()
    min_bytes = settings["leftover_min_mb"] * 1024 * 1024
    items = []
    for label in LIB_DIRS:
        for e in children(LIB / label):
            if orphan_whitelisted(e.name) or orphan_has_owner(e.name, inv):
                continue
            if label == "LaunchAgents" and agent_program_exists(e):
                continue
            size = du([e])
            # LaunchAgents are always shown: an orphan agent still runs
            if label != "LaunchAgents" and size < min_bytes:
                continue
            items.append(item(f"orphan:{e}", e.name, "Leftovers",
                              f"In {label}. No installed app seems to own this (best guess).",
                              paths=[e], how="trash", size=size))
    return items


GROUPS = {"installed": ("Installed apps & tools", installed_items),
          "caches": ("Caches", cache_items),
          "leftovers": ("Leftovers", leftover_items)}


# ── Trash ────────────────────────────────────────────────────
def trash(paths):
    # Move straight into ~/.Trash (no permission prompts); only root-owned items go through Finder.
    finder, errors = [], []
    for p in paths:
        src = Path(p)
        dest, n = HOME / ".Trash" / src.name, 1
        while dest.exists() or dest.is_symlink():
            dest, n = HOME / ".Trash" / f"{src.stem} {n}{src.suffix}", n + 1
        try:
            os.rename(src, dest)
        except PermissionError:
            finder.append(p)  # e.g. App Store apps owned by root
        except OSError as e:
            errors.append(f"{p}: {e.strerror}")
    if finder:
        code, _, err = finder_trash(finder)
        if code:
            errors.append(err.strip())
    return errors


def finder_trash(paths):
    # Finder asks for your admin password. Paths go one at a time so one failure doesn't stop the rest.
    script = ["on run argv", 'set failed to ""', "repeat with p in argv", "try",
              "set f to (POSIX file (p as text)) as alias",  # Finder can't take a raw POSIX path
              'tell application "Finder" to delete f',
              "on error e", 'set failed to failed & p & ": " & e & linefeed', "end try", "end repeat",
              'if failed is not "" then error failed', "end run"]
    return run(["osascript"] + sum([["-e", s] for s in script], []) + paths)


def blocked(item_id):
    if item_id == "android-emulator" and run(["pgrep", "-f", "qemu-system"])[0] == 0:
        return "An Android emulator is running. Close it and try again."
    return None
