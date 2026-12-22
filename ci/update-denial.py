"""Update Denial's release pin from its newest numbered upstream release.

`nix/package.nix` at the release tag supplies the package structure, so the
only pinned facts are the tag, its source lock, and the published hashes of
the shell and Flutter engine archives.
"""

import json
from pathlib import Path
import re
import subprocess
import sys

REPO = "denialwm/denial"
MANIFEST = Path("packages/denial/release.json")
FLAKE = Path("flake.nix")
NUMBERED_TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")
DIGEST = re.compile(r"sha256:[0-9a-f]{64}")


def gh(*args):
    """Run gh and return its parsed JSON output."""
    output = subprocess.check_output(["gh", *args], text=True)
    return json.loads(output) if output.strip() else None


def version(tag):
    return tuple(map(int, tag[1:].split(".")))


def newest_release():
    # Upstream marks numbered releases as prereleases, so filter manually.
    releases = [
        release
        for page in gh("api", "--paginate", "--slurp", f"repos/{REPO}/releases")
        for release in page
        if not release["draft"] and NUMBERED_TAG.fullmatch(release["tag_name"])
    ]
    if not releases:
        raise SystemExit("No numbered Denial releases found")
    return max(releases, key=lambda release: version(release["tag_name"]))


def asset_hashes(release):
    digests = {asset["name"]: asset.get("digest") for asset in release["assets"]}
    assets = {}
    for arch in ("aarch64", "x86_64"):
        assets[f"{arch}-linux"] = {"arch": arch}
        for key, name in (
            ("shell", f"denial-{release['tag_name'][1:]}"),
            ("engine", f"denial-flutter-engine-1.{release['tag_name'][1:]}"),
        ):
            filename = f"{name}-1-{arch}.pkg.tar.zst"
            digest = digests.get(filename) or ""
            if not DIGEST.fullmatch(digest):
                raise SystemExit(f"{release['tag_name']} is missing a SHA-256 digest for {filename}")
            assets[f"{arch}-linux"][key] = digest
    return assets


def update_flake(tag):
    flake = FLAKE.read_text()
    pin = re.search(r"denial-source = \{\s*url = \"github:" + re.escape(REPO) + r"/([^\"]+)\";", flake)
    if pin is None:
        raise SystemExit(f"{FLAKE} has no denial-source pin")
    FLAKE.write_text(flake.replace(pin.group(1), tag, 1))
    try:
        subprocess.run(["nix", "flake", "update", "denial-source"], check=True)
    except (OSError, subprocess.CalledProcessError):
        FLAKE.write_text(flake)
        raise


def main(check_only):
    manifest = json.loads(MANIFEST.read_text())
    release = newest_release()
    tag = release["tag_name"]
    if version(tag) <= version(manifest["tag"]):
        return
    if check_only:
        print(tag)
        return
    update_flake(tag)
    MANIFEST.write_text(
        json.dumps({"tag": tag, "assets": asset_hashes(release)}, indent=2) + "\n"
    )
    print(f"Updated Denial from {manifest['tag']} to {tag}", file=sys.stderr)


if __name__ == "__main__":
    # With --check, print the newer release tag and change nothing.
    main(check_only="--check" in sys.argv[1:])
