"""Refresh the official Denial Mobile ARM64 application packages."""

import base64
import io
import json
import re
import subprocess
import tarfile
from pathlib import Path
from urllib.request import Request, urlopen

MANIFEST = Path("packages/denial/apps.json")


def fields(data):
    result = {}
    key = None
    for line in data.decode().splitlines():
        if line.startswith("%") and line.endswith("%"):
            key = line[1:-1].lower()
        elif key and line:
            result[key] = line
            key = None
    return result


def package_database(repository, names):
    request = Request(
        f"{repository}/denial-phone.db",
        headers={"User-Agent": "nixos-cepheus-denial-updater"},
    )
    with urlopen(request, timeout=30) as response:
        compressed = response.read()
    database = subprocess.check_output(["zstd", "-dc"], input=compressed)
    packages = {}
    with tarfile.open(fileobj=io.BytesIO(database), mode="r:") as archive:
        for member in archive:
            if not member.isfile() or not member.name.endswith("/desc"):
                continue
            description = fields(archive.extractfile(member).read())
            name = description.get("name")
            if name in names:
                if name in packages:
                    raise SystemExit(f"Duplicate package in official database: {name}")
                packages[name] = description
    missing = sorted(set(names) - packages.keys())
    if missing:
        raise SystemExit(f"Official package database is missing: {', '.join(missing)}")
    return packages


def main():
    manifest = json.loads(MANIFEST.read_text())
    # Calls and Messages were merged upstream into denial-app-phone. Keep the
    # migration here so a stale manifest can recover without manual edits.
    packages = manifest["packages"]
    if "denial-app-phone" not in packages and {
        "denial-app-calls",
        "denial-app-messages",
    } <= packages.keys():
        del packages["denial-app-calls"]
        del packages["denial-app-messages"]
        packages["denial-app-phone"] = {}

    latest = package_database(manifest["repository"], packages)
    for name, old in packages.items():
        file = latest[name]["filename"]
        digest = latest[name]["sha256sum"]
        if not re.fullmatch(rf"{re.escape(name)}-[\w.+-]+-aarch64\.pkg\.tar\.zst", file):
            raise SystemExit(f"Invalid archive filename for {name}: {file}")
        if not re.fullmatch(r"[a-f0-9]{64}", digest):
            raise SystemExit(f"Invalid SHA-256 for {name}")
        hash_sri = "sha256-" + base64.b64encode(bytes.fromhex(digest)).decode()
        if old != {"file": file, "hash": hash_sri}:
            print(f"{name}: {old.get('file', '<missing>')} -> {file}")
            packages[name] = {"file": file, "hash": hash_sri}
    contents = json.dumps(manifest, indent=2) + "\n"
    if contents != MANIFEST.read_text():
        MANIFEST.write_text(contents)


if __name__ == "__main__":
    main()
