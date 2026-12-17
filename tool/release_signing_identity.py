"""Prepare the pinned release identity and verify every signed APK."""
import base64
import os
import pathlib
import re
import subprocess
import sys


def normalize_sha256(value):
    normalized = value.strip().replace(":", "").lower()
    if not re.fullmatch(r"[a-f0-9]{64}", normalized):
        raise ValueError("Invalid certificate fingerprint")
    return normalized


def keytool_fingerprint(output):
    # apksigner's existing automatic alias selection expects one private key.
    if len(re.findall(r"^Entry type: PrivateKeyEntry\s*$", output, re.M)) != 1:
        raise ValueError("Expected exactly one release private-key entry")
    entry = output.split("Entry type: PrivateKeyEntry", 1)[1]
    match = re.search(r"^\s*SHA256:\s*([a-fA-F0-9:]+)\s*$", entry, re.M)
    if not match:
        raise ValueError("Missing release certificate SHA-256")
    return normalize_sha256(match.group(1))


def verify_apk(output, expected):
    # Build Tools 37 labels signers by signature scheme instead of number.
    # Count all certificate digest lines except the unrelated source stamp;
    # unknown formats and multiple signer records must fail closed.
    lines = [line.strip() for line in output.splitlines()
             if "certificate SHA-256 digest:" in line
             and not line.lstrip().startswith("Source Stamp Signer")]
    if len(lines) != 1:
        raise ValueError(f"Expected one APK signer certificate; found {len(lines)}")
    match = re.fullmatch(
        r"(?:Signer #\d+|V(?:1|2|3(?:\.[01])?) Signer(?: #\d+)?:)"
        r"[ \t]+certificate SHA-256 digest:[ \t]*([a-fA-F0-9:]+)",
        lines[0],
    )
    if not match:
        raise ValueError("Unrecognized APK signer certificate output format")
    actual = normalize_sha256(match.group(1))
    pinned = normalize_sha256(expected)
    if actual != pinned:
        raise ValueError(f"APK signer SHA-256 mismatch (expected {pinned}, got {actual})")


def prepare():
    encoded = "".join(os.environ.get("KEYSTORE", "").split())
    if not encoded:
        print("::warning::No signing key. Release publication disabled.")
        return
    password = "".join(os.environ.get("PASSWORD", "").split())
    if not password:
        raise ValueError("Missing release signing password")
    path = pathlib.Path(os.environ["RUNNER_TEMP"]) / "key.p12"
    try:
        path.write_bytes(base64.b64decode(encoded, validate=True))
        path.chmod(0o600)
        env = dict(os.environ, PASSWORD=password)
        result = subprocess.run(
            ["keytool", "-J-Duser.language=en", "-J-Duser.country=US",
             "-list", "-v", "-storetype", "PKCS12", "-keystore", str(path),
             "-storepass:env", "PASSWORD"],
            env=env, capture_output=True, text=True, check=True,
        )
        digest = keytool_fingerprint(result.stdout)
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
            out.write(f"sha256={digest}\n")
    finally:
        # Do not retain the private key across dependency resolution or builds.
        path.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--verify-apk"]:
            try:
                verify_apk(sys.stdin.read(), os.environ["EXPECTED_SHA256"])
            except ValueError as error:
                sys.exit(f"APK release certificate verification failed: {error}")
            print("PASS: APK release certificate matches")
        else:
            prepare()
    except Exception:
        # Do not dump keystore data, passwords, or subprocess environment.
        sys.exit("Release signing identity check failed. Check the permanent signing key and password.")
