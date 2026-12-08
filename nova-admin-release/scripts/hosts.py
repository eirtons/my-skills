"""List direct Composer consumers of inova/nova-admin under configured roots."""

import argparse
import json
import os
import sys
from pathlib import Path


PACKAGE = "inova/nova-admin"
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "nova-admin-release/roots.txt"
SKIP_DIRS = {".git", "vendor", "node_modules"}


def inspect_project(directory):
    manifest = json.loads((directory / "composer.json").read_text(encoding="utf-8"))
    for section in ("require", "require-dev"):
        if PACKAGE in manifest.get(section, {}):
            break
    else:
        return None

    lockfile = directory / "composer.lock"
    lock = json.loads(lockfile.read_text(encoding="utf-8")) if lockfile.exists() else {}
    packages = lock.get("packages", []) + lock.get("packages-dev", [])
    entry = next((p for p in packages if p["name"] == PACKAGE), {})
    return {"directory": str(directory), "section": section, "constraint": manifest[section][PACKAGE],
            "locked": entry.get("version"), "dist_type": entry.get("dist", {}).get("type")}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=CONFIG)
    parser.add_argument("--root", action="append", default=[], help="additional root for this run")
    args = parser.parse_args()
    roots = list(args.root)
    if args.config.is_file():
        roots.extend(line.strip() for line in args.config.read_text(encoding="utf-8").splitlines()
                     if line.strip() and not line.lstrip().startswith("#"))
    if not roots:
        parser.error(f"No scan roots. Set --root or add directories to {args.config}")

    errors = []
    visited = set()
    for raw in roots:
        root = Path(raw).expanduser()
        if not root.is_absolute() or not root.is_dir():
            errors.append(f"Invalid scan root: {raw}")
            continue
        for dirname, dirs, files in os.walk(root.resolve(), onerror=lambda err: errors.append(str(err))):
            directory = Path(dirname)
            if directory in visited:
                dirs.clear()
                continue
            visited.add(directory)
            dirs[:] = sorted(name for name in dirs if name not in SKIP_DIRS and not name.startswith("."))
            if "composer.json" in files:
                try:
                    host = inspect_project(directory)
                except (OSError, ValueError, TypeError, AttributeError, KeyError) as err:
                    errors.append(f"{directory}: {err}")
                    continue
                if host:
                    print(json.dumps(host, ensure_ascii=False))
    for error in errors:
        print(error, file=sys.stderr)
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
