"""List direct Composer consumers of an inova core package under configured roots."""

import argparse
import json
import os
import sys
from pathlib import Path


DEFAULT_PACKAGE = "inova/nova-admin"
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "nova-admin-release/roots.txt"
SKIP_DIRS = {".git", "vendor", "node_modules"}


def normalize_package(name):
    name = name.strip()
    return name if "/" in name else f"inova/{name}"


def inspect_project(directory, package):
    manifest = json.loads((directory / "composer.json").read_text(encoding="utf-8"))
    if manifest.get("name") == package:
        return None
    for section in ("require", "require-dev"):
        if package in manifest.get(section, {}):
            break
    else:
        return None

    lockfile = directory / "composer.lock"
    lock = json.loads(lockfile.read_text(encoding="utf-8")) if lockfile.exists() else {}
    packages = lock.get("packages", []) + lock.get("packages-dev", [])
    entry = next((p for p in packages if p["name"] == package), {})
    return {
        "directory": str(directory),
        "package": package,
        "project_type": manifest.get("type", "project"),
        "section": section,
        "constraint": manifest[section][package],
        "locked": entry.get("version"),
        "dist_type": entry.get("dist", {}).get("type"),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", default=DEFAULT_PACKAGE,
                        help="target Composer package (e.g. inova/nova-admin or inova/nova-rewrite)")
    parser.add_argument("--config", type=Path, default=CONFIG)
    parser.add_argument("--root", action="append", default=[], help="additional root for this run")
    args = parser.parse_args()
    package = normalize_package(args.package)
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
                    host = inspect_project(directory, package)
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
