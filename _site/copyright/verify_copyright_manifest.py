#!/usr/bin/env python3
"""Copyright evidence verification utility for BAGUET 1.0."""

import hashlib
import json
import sys
from pathlib import Path

COPYRIGHT_DIR = Path(__file__).resolve().parent
MANIFEST_PATH = COPYRIGHT_DIR / "COPYRIGHT-MANIFEST-1.0.json"
OTS_PATH = COPYRIGHT_DIR / "COPYRIGHT-MANIFEST-1.0.json.ots"
REPO_ROOT = COPYRIGHT_DIR.parent
OTS_MAGIC = b"\x00OpenTimestamps\x00\x00Proof\x00\xbf\x89\xe2\xe8\x84\xe8\x92\x94\x01\x08"


def _compute_merkle_root(files_hashes: dict[str, str]) -> str:
    sorted_keys = sorted(files_hashes.keys())
    level = [
        hashlib.sha256(f"{k}:{files_hashes[k]}".encode("utf-8")).hexdigest()
        for k in sorted_keys
    ]
    while len(level) > 1:
        if len(level) % 2 == 1:
            level.append(level[-1])
        level = [
            hashlib.sha256((a + b).encode("ascii")).hexdigest()
            for a, b in zip(level[0::2], level[1::2])
        ]
    return level[0]


def verify_copyright_manifest() -> bool:
    if not MANIFEST_PATH.is_file():
        print(f"[FAIL] Manifest not found: {MANIFEST_PATH}", file=sys.stderr)
        return False

    data = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    files_map = data.get("files", {})
    if len(files_map) != 7:
        print(f"[FAIL] Expected 7 files in manifest, got {len(files_map)}", file=sys.stderr)
        return False

    for rel_path, expected_hash in files_map.items():
        file_path = REPO_ROOT / rel_path
        if not file_path.is_file():
            print(f"[FAIL] Missing file: {rel_path}", file=sys.stderr)
            return False
        actual_hash = hashlib.sha256(file_path.read_bytes()).hexdigest()
        if actual_hash != expected_hash:
            print(f"[FAIL] Hash mismatch for {rel_path}: expected {expected_hash}, got {actual_hash}", file=sys.stderr)
            return False

    recomputed_merkle = _compute_merkle_root(files_map)
    expected_merkle = data.get("merkle_root_sha256", "")
    if recomputed_merkle != expected_merkle:
        print(
            f"[FAIL] Merkle root mismatch: expected {expected_merkle}, got {recomputed_merkle}",
            file=sys.stderr,
        )
        return False

    if not OTS_PATH.is_file():
        print(f"[FAIL] OpenTimestamps receipt not found: {OTS_PATH}", file=sys.stderr)
        return False
    ots_bytes = OTS_PATH.read_bytes()
    manifest_digest = hashlib.sha256(MANIFEST_PATH.read_bytes()).digest()
    if (
        not ots_bytes.startswith(OTS_MAGIC)
        or len(ots_bytes) <= len(OTS_MAGIC) + 32 + 4
        or ots_bytes[len(OTS_MAGIC):len(OTS_MAGIC) + 32] != manifest_digest
    ):
        print("[FAIL] Invalid, incomplete, or mismatched OpenTimestamps receipt", file=sys.stderr)
        return False

    print(f"[OK] ALL 7 COPYRIGHT MANIFEST FILES VERIFIED IDENTICAL (Merkle Root: {recomputed_merkle})")
    return True


if __name__ == "__main__":
    if "--verify" in sys.argv or len(sys.argv) == 1:
        sys.exit(0 if verify_copyright_manifest() else 1)
    print("Usage: python3 copyright/verify_copyright_manifest.py --verify")
    sys.exit(1)
