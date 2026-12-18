"""Publish only explicitly supplied build assets to a separate public repository.

The GH_TOKEN environment variable is supplied only by the release job.
Never copy source, symbols, signing keys, or repository history.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys


def gh(*args, check=True):
    return subprocess.run(["gh", *args], check=check, capture_output=True, text=True)


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return "sha256:" + h.hexdigest()


def publish(repo, tag, title, files):
    if not os.environ.get("GH_TOKEN"):
        raise ValueError("Set GH_RELEASE_TOKEN in source repository Actions secrets")
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
        raise ValueError("Invalid RELEASE_REPO")
    if repo.lower() == os.environ.get("GITHUB_REPOSITORY", "").lower():
        raise ValueError("RELEASE_REPO must be a separate repository")
    if not re.fullmatch(r"build-[1-9][0-9]*", tag):
        raise ValueError("Invalid build tag")
    target = json.loads(gh("api", "repos/" + repo).stdout)
    if target.get("private") is not False:
        raise ValueError("Release destination must be public")
    expected = {}
    for file in files:
        path = Path(file)
        if not path.is_file() or path.name in expected or path.stat().st_size == 0:
            raise ValueError("Missing, empty or duplicate build asset")
        expected[path.name] = (path.stat().st_size, digest(path))
    if not expected:
        raise ValueError("No build assets")
    def lookup():
        pages = json.loads(gh("api", "repos/" + repo + "/releases?per_page=100",
                              "--paginate", "--slurp").stdout)
        return next((release for page in pages for release in page
                     if release["tag_name"] == tag), None)
    release = lookup()
    if release is None:
        gh("release", "create", tag, "--repo", repo, "--draft", "--title", title,
           "--notes", "Automatic application release.")
        release = lookup()
    if release is None:
        raise ValueError("Draft release was not created")
    endpoint = "repos/" + repo + "/releases/" + str(release["id"])
    if release["draft"]:
        gh("release", "upload", tag, *files, "--repo", repo, "--clobber")
        release = json.loads(gh("api", endpoint).stdout)
    actual = {asset["name"]: (asset["size"], asset.get("digest"))
              for asset in release["assets"]}
    if actual != expected:
        raise ValueError("Public release asset names, sizes or SHA-256 checksums do not match")
    if release["draft"]:
        gh("release", "edit", tag, "--repo", repo, "--draft=false", "--latest")
    print("Verified public release:", repo, tag)


if __name__ == "__main__":
    try:
        publish(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:])
    except (ValueError, subprocess.CalledProcessError, OSError) as exc:
        # Do not print subprocess environment, token, or raw response bodies.
        print("Public release publishing failed:", type(exc).__name__,
              str(exc) if isinstance(exc, ValueError) else "Check destination and token permissions.",
              file=sys.stderr)
        sys.exit(1)
