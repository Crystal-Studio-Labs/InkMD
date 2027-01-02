#!/usr/bin/env python3
"""Generate and verify Ed25519-signed InkMD update.json manifests.

Private key is read strictly from the UPDATE_SIGNING_PRIVATE_KEY environment
variable (PEM Ed25519 private key OR raw/PKCS#8 base64). Never write or commit
private keys to the repository.

Uses Python `cryptography` when installed, with automatic fallback to OpenSSL
(`openssl pkeyutl -sign/-verify -rawin`) for zero-pip portability.
"""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Optional

try:
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.ed25519 import (
        Ed25519PrivateKey,
        Ed25519PublicKey,
    )

    HAS_CRYPTOGRAPHY = True
except ImportError:
    HAS_CRYPTOGRAPHY = False


DEFAULT_REPO = "Crystal-Studio-Labs/InkMD"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(262144), b""):
            h.update(chunk)
    return h.hexdigest()


def canonical_payload_bytes(manifest: dict[str, Any]) -> bytes:
    """Serialize manifest without signature field deterministically."""
    payload = {k: v for k, v in manifest.items() if k != "signature"}
    return json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def classify_asset(filename: str) -> dict[str, str]:
    lower = filename.lower()
    if lower.endswith(".appimage"):
        return {"platform": "linux", "arch": "x64", "kind": "appimage"}
    if lower.endswith(".deb"):
        return {"platform": "linux", "arch": "x64", "kind": "deb"}
    if lower.endswith("-linux-x64-setup.run"):
        return {"platform": "linux", "arch": "x64", "kind": "run"}
    if lower.endswith("-linux-x64.tar.gz"):
        return {"platform": "linux", "arch": "x64", "kind": "tarball"}
    if lower.endswith("-windows-x64-setup.exe"):
        return {"platform": "windows", "arch": "x64", "kind": "installer"}
    if lower.endswith("-windows-x64.zip"):
        return {"platform": "windows", "arch": "x64", "kind": "zip"}
    if lower.endswith(".aab"):
        return {"platform": "android", "arch": "universal", "kind": "aab"}
    if lower.endswith(".apk"):
        arch = "universal"
        for candidate in ("arm64-v8a", "armeabi-v7a", "x86_64"):
            if candidate in lower:
                arch = candidate
                break
        kind = "apk-direct" if "direct" in lower else "apk"
        return {"platform": "android", "arch": arch, "kind": kind}
    if lower.endswith("-web.tar.gz"):
        return {"platform": "web", "arch": "any", "kind": "bundle"}
    return {"platform": "unknown", "arch": "unknown", "kind": "file"}


def _ed25519_pkcs8_pem_from_raw_seed(seed: bytes) -> bytes:
    # RFC 8410 ASN.1 prefix for Ed25519 PKCS#8 private key wrapping 32-byte seed.
    der = bytes.fromhex("302e020100300506032b657004220420") + seed
    b64 = base64.encodebytes(der).decode("ascii")
    return f"-----BEGIN PRIVATE KEY-----\n{b64}-----END PRIVATE KEY-----\n".encode("ascii")


def _ed25519_spki_pem_from_raw_pub(raw_pub: bytes) -> bytes:
    # RFC 8410 ASN.1 prefix for Ed25519 SubjectPublicKeyInfo wrapping 32-byte public key.
    der = bytes.fromhex("302a300506032b6570032100") + raw_pub
    b64 = base64.encodebytes(der).decode("ascii")
    return f"-----BEGIN PUBLIC KEY-----\n{b64}-----END PUBLIC KEY-----\n".encode("ascii")


def _normalize_private_key_pem(raw_key: str) -> bytes:
    stripped = raw_key.strip().replace("\\n", "\n")
    if "BEGIN " in stripped:
        return (stripped + "\n").encode("utf-8")
    decoded = base64.b64decode(stripped)
    if len(decoded) == 32:
        return _ed25519_pkcs8_pem_from_raw_seed(decoded)
    if len(decoded) == 64:
        return _ed25519_pkcs8_pem_from_raw_seed(decoded[:32])
    b64 = base64.encodebytes(decoded).decode("ascii")
    return f"-----BEGIN PRIVATE KEY-----\n{b64}-----END PRIVATE KEY-----\n".encode("ascii")


def _normalize_public_key_pem(raw_key: str) -> bytes:
    stripped = raw_key.strip().replace("\\n", "\n")
    if "BEGIN " in stripped:
        return (stripped + "\n").encode("utf-8")
    decoded = base64.b64decode(stripped)
    if len(decoded) == 32:
        return _ed25519_spki_pem_from_raw_pub(decoded)
    b64 = base64.encodebytes(decoded).decode("ascii")
    return f"-----BEGIN PUBLIC KEY-----\n{b64}-----END PUBLIC KEY-----\n".encode("ascii")


def sign_bytes_ed25519(data: bytes, raw_private_key: str) -> str:
    pem = _normalize_private_key_pem(raw_private_key)
    if HAS_CRYPTOGRAPHY:
        key = serialization.load_pem_private_key(pem, password=None)
        if not isinstance(key, Ed25519PrivateKey):
            raise ValueError("UPDATE_SIGNING_PRIVATE_KEY is not an Ed25519 private key.")
        return base64.b64encode(key.sign(data)).decode("ascii")

    if not shutil.which("openssl"):
        raise RuntimeError("Neither Python 'cryptography' nor 'openssl' is available for Ed25519 signing.")

    with tempfile.TemporaryDirectory(prefix="inkmd-sign-") as td:
        td_path = Path(td)
        key_file = td_path / "key.pem"
        msg_file = td_path / "payload.bin"
        sig_file = td_path / "sig.bin"
        fd = os.open(key_file, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "wb") as kf:
            kf.write(pem)
        msg_file.write_bytes(data)
        proc = subprocess.run(
            ["openssl", "pkeyutl", "-sign", "-inkey", str(key_file), "-rawin", "-in", str(msg_file), "-out", str(sig_file)],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"openssl Ed25519 sign failed: {proc.stderr.strip()}")
        return base64.b64encode(sig_file.read_bytes()).decode("ascii")


def verify_bytes_ed25519(data: bytes, sig_b64: str, raw_public_key: str) -> bool:
    sig_bytes = base64.b64decode(sig_b64)
    pem = _normalize_public_key_pem(raw_public_key)
    if HAS_CRYPTOGRAPHY:
        pub = serialization.load_pem_public_key(pem)
        if not isinstance(pub, Ed25519PublicKey):
            raise ValueError("Public key is not an Ed25519 public key.")
        try:
            pub.verify(sig_bytes, data)
            return True
        except Exception:
            return False

    if not shutil.which("openssl"):
        raise RuntimeError("Neither Python 'cryptography' nor 'openssl' is available for Ed25519 verification.")

    with tempfile.TemporaryDirectory(prefix="inkmd-verify-") as td:
        td_path = Path(td)
        pub_file = td_path / "pub.pem"
        msg_file = td_path / "payload.bin"
        sig_file = td_path / "sig.bin"
        pub_file.write_bytes(pem)
        msg_file.write_bytes(data)
        sig_file.write_bytes(sig_bytes)
        proc = subprocess.run(
            [
                "openssl",
                "pkeyutl",
                "-verify",
                "-pubin",
                "-inkey",
                str(pub_file),
                "-rawin",
                "-in",
                str(msg_file),
                "-sigfile",
                str(sig_file),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        return proc.returncode == 0


def read_pubspec_build_number(repo_root: Path) -> int:
    pubspec = repo_root / "apps/flutter/pubspec.yaml"
    if pubspec.is_file():
        m = re.search(r"^version:\s*[0-9]+\.[0-9]+\.[0-9]+\+([0-9]+)\s*$", pubspec.read_text(encoding="utf-8"), re.M)
        if m:
            return int(m.group(1))
    return 1


def build_manifest(
    artifacts_dir: Path,
    tag: str,
    repo: str,
    build_number: int,
    min_supported: str,
    notes: str,
    base_url: Optional[str],
) -> dict[str, Any]:
    version = tag.lstrip("v")
    dl_base = base_url.rstrip("/") if base_url else f"https://github.com/{repo}/releases/download/{tag}"

    files = sorted(
        p for p in artifacts_dir.iterdir() if p.is_file() and p.name.startswith("InkMD-")
    )
    if not files:
        raise FileNotFoundError(f"No InkMD-* release artifacts found in {artifacts_dir}")

    assets: dict[str, dict[str, Any]] = {}
    for f in files:
        meta = classify_asset(f.name)
        assets[f.name] = {
            "url": f"{dl_base}/{f.name}",
            "sha256": sha256_file(f),
            "sizeBytes": f.stat().st_size,
            "platform": meta["platform"],
            "arch": meta["arch"],
            "kind": meta["kind"],
        }

    return {
        "schemaVersion": 1,
        "version": version,
        "buildNumber": build_number,
        "tag": tag,
        "releaseDate": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "minSupportedVersion": min_supported,
        "notes": notes,
        "notesUrl": f"https://github.com/{repo}/releases/tag/{tag}",
        "assets": assets,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate or verify signed InkMD update.json manifest.")
    parser.add_argument("--verify", metavar="MANIFEST_JSON", help="Verify signature on an existing update.json.")
    parser.add_argument("--public-key", help="Ed25519 public key (PEM or base64) for --verify (or UPDATE_SIGNING_PUBLIC_KEY env).")
    parser.add_argument("--artifacts-dir", type=Path, help="Directory containing InkMD-* release artifacts.")
    parser.add_argument("--tag", help="Release tag (e.g. v1.0.4).")
    parser.add_argument("--repo", default=DEFAULT_REPO, help="GitHub owner/repo.")
    parser.add_argument("--build-number", type=int, help="Numeric build number (defaults to pubspec.yaml).")
    parser.add_argument("--min-supported", default="1.0.0", help="Minimum supported version for immediate updates.")
    parser.add_argument("--notes", default="", help="Optional short release notes summary.")
    parser.add_argument("--base-url", help="Override download URL base.")
    parser.add_argument("--output", type=Path, help="Output path for update.json (default: <artifacts-dir>/update.json).")
    parser.add_argument("--sig-output", type=Path, help="Output path for detached signature (default: <output>.sig).")
    parser.add_argument("--allow-unsigned", action="store_true", help="Allow dry-run manifest generation without private key.")
    args = parser.parse_args()

    if args.verify:
        manifest_path = Path(args.verify)
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        sig_b64 = data.get("signature", "")
        sig_sidecar = manifest_path.with_suffix(manifest_path.suffix + ".sig")
        if not sig_b64 and sig_sidecar.is_file():
            sig_b64 = sig_sidecar.read_text(encoding="utf-8").strip()
        pub_key = args.public_key or os.environ.get("UPDATE_SIGNING_PUBLIC_KEY", "")
        if not sig_b64:
            print("FAIL: Manifest contains no signature.", file=sys.stderr)
            return 1
        if not pub_key:
            print("FAIL: Missing public key (--public-key or UPDATE_SIGNING_PUBLIC_KEY).", file=sys.stderr)
            return 1
        ok = verify_bytes_ed25519(canonical_payload_bytes(data), sig_b64, pub_key)
        if ok:
            print(f"PASS: Valid Ed25519 signature for {manifest_path}")
            return 0
        print(f"FAIL: Invalid Ed25519 signature for {manifest_path}", file=sys.stderr)
        return 1

    if not args.artifacts_dir or not args.tag:
        parser.error("--artifacts-dir and --tag are required unless --verify is used.")

    repo_root = Path(__file__).resolve().parent.parent
    build_number = args.build_number if args.build_number is not None else read_pubspec_build_number(repo_root)
    manifest = build_manifest(
        artifacts_dir=args.artifacts_dir,
        tag=args.tag,
        repo=args.repo,
        build_number=build_number,
        min_supported=args.min_supported,
        notes=args.notes,
        base_url=args.base_url,
    )

    priv_key = os.environ.get("UPDATE_SIGNING_PRIVATE_KEY", "").strip()
    out_path = args.output or (args.artifacts_dir / "update.json")
    sig_path = args.sig_output or Path(f"{out_path}.sig")

    if priv_key:
        sig_b64 = sign_bytes_ed25519(canonical_payload_bytes(manifest), priv_key)
        manifest["signature"] = sig_b64
        sig_path.write_text(sig_b64 + "\n", encoding="utf-8")
        print(f"Signed update manifest written to {out_path} and {sig_path} ({len(manifest['assets'])} assets).")
    elif args.allow_unsigned:
        manifest["signature"] = ""
        print(f"WARNING: Unsigned dry-run manifest written to {out_path} ({len(manifest['assets'])} assets).", file=sys.stderr)
    else:
        print("ERROR: UPDATE_SIGNING_PRIVATE_KEY environment variable is not set.", file=sys.stderr)
        return 1

    out_path.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
