#!/usr/bin/env python3
"""Verify pinned Linux native and hosted wakelock inputs offline."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

HEX_256 = re.compile(r"^[0-9a-f]{64}$")
NATIVE_NAMES = {"simdutf"}


def _load_json(path: Path, errors: list[str]) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        errors.append(f"{path}: cannot load JSON: {error}")
        return {}
    if not isinstance(value, dict):
        errors.append(f"{path}: top-level value must be an object")
        return {}
    return value


def _require_text(value: Any, label: str, errors: list[str]) -> str:
    if not isinstance(value, str) or not value.strip():
        errors.append(f"{label}: must be non-empty text")
        return ""
    return value


def _validate_native(root: Path, errors: list[str]) -> None:
    manifest_path = root / "linux/packaging/native-inputs.json"
    manifest = _load_json(manifest_path, errors)
    if manifest.get("formatVersion") != 1:
        errors.append(f"{manifest_path}: formatVersion must be 1")


    inputs = manifest.get("inputs")
    if not isinstance(inputs, dict) or set(inputs) != NATIVE_NAMES:
        errors.append(f"{manifest_path}: inputs must be exactly {sorted(NATIVE_NAMES)}")
        return

    for name, value in inputs.items():
        label = f"{manifest_path}: inputs.{name}"
        if not isinstance(value, dict):
            errors.append(f"{label}: must be an object")
            continue
        version = _require_text(value.get("version"), f"{label}.version", errors)
        url = _require_text(value.get("url"), f"{label}.url", errors)
        _require_text(value.get("provenance"), f"{label}.provenance", errors)
        if url and not url.startswith("https://"):
            errors.append(f"{label}.url: production source must use HTTPS")
        if version and url and version not in url:
            errors.append(f"{label}.url: must identify declared version {version}")
        if value.get("kind") != "archive":
            errors.append(f"{label}.kind: must be archive")
        checksum = value.get("sha256")
        if not isinstance(checksum, str) or HEX_256.fullmatch(checksum) is None:
            errors.append(f"{label}.sha256: must be a lowercase full SHA-256")

    cmake_path = root / "linux/CMakeLists.txt"
    try:
        cmake = cmake_path.read_text(encoding="utf-8")
    except OSError as error:
        errors.append(f"{cmake_path}: cannot read: {error}")
        cmake = ""
    simdutf = inputs.get("simdutf")
    if isinstance(simdutf, dict):
        simdutf_url = simdutf.get("url")
        simdutf_sha256 = simdutf.get("sha256")
        if isinstance(simdutf_url, str) and simdutf_url and f"URL {simdutf_url}" not in cmake:
            errors.append(f"{cmake_path}: simdutf URL differs from native-inputs.json")
        if (
            isinstance(simdutf_sha256, str)
            and HEX_256.fullmatch(simdutf_sha256) is not None
            and f"URL_HASH SHA256={simdutf_sha256}" not in cmake
        ):
            errors.append(f"{cmake_path}: simdutf SHA-256 differs from native-inputs.json")


def _validate_wakelock(root: Path, errors: list[str]) -> None:
    lock_path = root / "pubspec.lock"
    try:
        lock = lock_path.read_text(encoding="utf-8")
    except OSError as error:
        errors.append(f"{lock_path}: cannot read: {error}")
        return

    for name in ("wakelock_plus", "wakelock_plus_platform_interface"):
        entry = re.search(rf"^  {name}:\n((?:    [^\n]*\n)+)", lock, re.MULTILINE)
        body = entry.group(1) if entry else ""
        if not re.search(r"^    source: hosted$", body, re.MULTILINE) or not re.search(
            r'^      url: "https://pub\.dev"$', body, re.MULTILINE
        ):
            errors.append(f"{lock_path}: {name} must resolve from pub.dev")
        if not re.search(r'^      sha256: "?[0-9a-f]{64}"?$', body, re.MULTILINE):
            errors.append(f"{lock_path}: {name} must have a SHA-256 checksum")


def validate(root: Path) -> list[str]:
    errors: list[str] = []
    _validate_native(root, errors)
    _validate_wakelock(root, errors)
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    arguments = parser.parse_args()
    errors = validate(arguments.root.resolve())
    if errors:
        print("Runtime input provenance verification failed:", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1
    print("Runtime input provenance verified offline")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
