#!/usr/bin/env python3
"""Regression tests for verified FlutterTV engine provisioning."""

from __future__ import annotations

import hashlib
import os
import shutil
import stat
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
FETCH_ENGINE = ROOT / "tvos/scripts/fetch_engine.sh"
SDK_VERSION = "3.50.2"
RELEASE = f"engine-{'a' * 40}"
VARIANTS = (
    "host_debug_unopt",
    "host_release",
    "tvos_debug_sim_arm64",
    "tvos_release_arm64",
)


class FetchTvosEngineTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory(prefix="plebeian-tvos-engine-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.tvos = self.root / "tvos"
        (self.tvos / "scripts").mkdir(parents=True)
        shutil.copy2(FETCH_ENGINE, self.tvos / "scripts/fetch_engine.sh")
        (self.tvos / "engine.version").write_text(f"{SDK_VERSION}\n", encoding="utf-8")
        (self.tvos / "engine.release").write_text(f"{RELEASE}\n", encoding="utf-8")
        (self.root / "pubspec.yaml").write_text("version: 1.2.3+4\n", encoding="utf-8")
        self.cache = self.root / "cache"
        self.archives = self.root / "archives"
        self.archives.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.flutter = self.root / "flutter" / "bin" / "flutter"
        self.flutter.parent.mkdir(parents=True)
        self._write_flutter_version(SDK_VERSION)
        self._write_executable(
            self.bin / "curl",
            """#!/usr/bin/env bash
set -euo pipefail
output=
url=
while (( $# )); do
  case "$1" in
    -o) output="$2"; shift 2 ;;
    https://*) url="$1"; shift ;;
    *) shift ;;
  esac
done
cp "$FIXTURE_ARCHIVES/$(basename "$url")" "$output"
""",
        )
        self.env = os.environ | {
            "PATH": f"{self.bin}{os.pathsep}{os.environ['PATH']}",
            "FIXTURE_ARCHIVES": self.archives.as_posix(),
            "FLUTTER_ROOT": self.flutter.parent.parent.as_posix(),
            "FLUTTER_TVOS_ENGINE_CACHE": self.cache.as_posix(),
            "FLUTTER_TVOS_RELEASES_URL": "https://example.invalid/engine-artifacts",
        }

    @staticmethod
    def _write_executable(path: Path, content: str) -> None:
        path.write_text(content, encoding="utf-8", newline="\n")
        path.chmod(path.stat().st_mode | stat.S_IXUSR)

    def _write_flutter_version(self, version: str) -> None:
        self._write_executable(
            self.flutter,
            f"""#!/usr/bin/env bash
printf '%s\\n' '{{"frameworkVersion":"{version}"}}'
""",
        )

    def _write_archives(self, marker: str) -> Path:
        checksums = []
        for variant in VARIANTS:
            path = self.archives / f"{variant}.zip"
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr(f"{variant}/marker.txt", marker)
            checksums.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n")
        manifest = "".join(checksums).encode()
        (self.tvos / "engine.sha256").write_bytes(manifest)
        return self.cache / f"{RELEASE}-{hashlib.sha256(manifest).hexdigest()}"

    def _run(self) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["bash", "tvos/scripts/fetch_engine.sh"],
            cwd=self.root,
            env=self.env,
            check=False,
            capture_output=True,
            text=True,
        )

    def test_verified_archives_install_and_reuse_matching_cache(self) -> None:
        engine = self._write_archives("reviewed engine")

        first = self._run()

        self.assertEqual(first.returncode, 0, first.stderr)
        for variant in VARIANTS:
            marker = engine / "out" / variant / "marker.txt"
            self.assertEqual(marker.read_text(encoding="utf-8"), "reviewed engine")
        for archive in self.archives.iterdir():
            archive.unlink()

        second = self._run()

        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertIn("using verified cached engine", second.stdout)

    def test_checksum_mismatch_leaves_no_partial_engine(self) -> None:
        engine = self._write_archives("reviewed engine")
        with zipfile.ZipFile(self.archives / "tvos_release_arm64.zip", "w") as archive:
            archive.writestr("tvos_release_arm64/marker.txt", "unreviewed engine")

        result = self._run()

        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(engine.exists())
        self.assertEqual(list(self.cache.glob(".engine.*")), [])

    def test_checksum_change_uses_a_fresh_cache_without_stale_files(self) -> None:
        first_engine = self._write_archives("first engine")
        first = self._run()
        self.assertEqual(first.returncode, 0, first.stderr)
        stale = first_engine / "stale-from-previous-archive"
        stale.write_text("stale", encoding="utf-8")
        second_engine = self._write_archives("second engine")

        second = self._run()

        self.assertEqual(second.returncode, 0, second.stderr)
        marker = second_engine / "out/tvos_debug_sim_arm64/marker.txt"
        self.assertEqual(marker.read_text(encoding="utf-8"), "second engine")
        self.assertFalse((second_engine / stale.name).exists())
        self.assertIn(second_engine.name, (self.tvos / "Flutter/Generated.xcconfig").read_text())

    def test_flutter_version_mismatch_stops_before_downloading(self) -> None:
        self._write_archives("reviewed engine")
        self._write_flutter_version("3.50.3")

        result = self._run()

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("requires Flutter 3.50.2; found 3.50.3", result.stderr)
        self.assertFalse(self.cache.exists())


if __name__ == "__main__":
    unittest.main()
