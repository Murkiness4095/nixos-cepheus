"""Update Denial's release assets and the matching source lock."""

import json
from pathlib import Path
import re
import subprocess


REPO = "denialwm/denial"
MANIFEST = Path("packages/denial/release.json")
FLAKE = Path("flake.nix")
NUMBERED_TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")


def version(tag):
    return tuple(map(int, tag[1:].split(".")))


def main():
    current = json.loads(MANIFEST.read_text())["tag"]
    releases = json.loads(subprocess.check_output(
        ["gh", "api", "--paginate", "--slurp", f"repos/{REPO}/releases"],
        text=True,
    ))
    # Upstream marks its numbered releases as prereleases.
    candidates = [
        release for page in releases for release in page
        if not release["draft"] and NUMBERED_TAG.fullmatch(release["tag_name"])
    ]
    if not candidates:
        raise SystemExit("No numbered Denial releases found")
    release = max(candidates, key=lambda entry: version(entry["tag_name"]))
    tag = release["tag_name"]
    if version(tag) <= version(current):
        return

    digests = {asset["name"]: asset.get("digest") for asset in release["assets"]}
    assets = {}
    for arch in ("aarch64", "x86_64"):
        assets[f"{arch}-linux"] = {"arch": arch}
        for key, name in (
            ("shell", f"denial-{tag[1:]}"),
            ("engine", f"denial-flutter-engine-1.{tag[1:]}"),
        ):
            filename = f"{name}-1-{arch}.pkg.tar.zst"
            digest = digests.get(filename) or ""
            if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
                raise SystemExit(f"{tag} is missing a SHA-256 digest for {filename}")
            assets[f"{arch}-linux"][key] = digest

    flake = FLAKE.read_text()
    previous = f'"github:{REPO}/{current}"'
    if flake.count(previous) != 1:
        raise SystemExit(f"{FLAKE} does not match the Denial release manifest")
    FLAKE.write_text(flake.replace(previous, f'"github:{REPO}/{tag}"'))
    try:
        subprocess.run(["nix", "flake", "update", "denial-source"], check=True)
    except (OSError, subprocess.CalledProcessError):
        FLAKE.write_text(flake)
        raise
    MANIFEST.write_text(json.dumps({"tag": tag, "assets": assets}, indent=2) + "\n")


if __name__ == "__main__":
    main()
