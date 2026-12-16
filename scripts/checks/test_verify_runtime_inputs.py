#!/usr/bin/env python3

import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("verify_runtime_inputs.py")
SPEC = importlib.util.spec_from_file_location("verify_runtime_inputs", SCRIPT)
CHECKER = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(CHECKER)
REPOSITORY = Path(__file__).resolve().parents[2]

FIXTURES = (
    "pubspec.lock",
    "linux/CMakeLists.txt",
    "linux/packaging/native-inputs.json",
)


class RuntimeInputVerifierTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name) / "worktree"
        self._copy_fixtures(self.root)

    def _copy_fixtures(self, root: Path) -> None:
        for relative in FIXTURES:
            destination = root / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(REPOSITORY / relative, destination)

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def _json(self, relative: str) -> dict:
        return json.loads((self.root / relative).read_text(encoding="utf-8"))

    def _write_json(self, relative: str, payload: dict) -> None:
        (self.root / relative).write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    def test_reviewed_inputs_pass_library_and_offline_cli(self) -> None:
        self.assertEqual([], CHECKER.validate(self.root))
        completed = subprocess.run(
            [sys.executable, str(SCRIPT), "--root", str(self.root)],
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(0, completed.returncode, completed.stdout + completed.stderr)
        self.assertIn("verified offline", completed.stdout)

    def test_rejects_linux_cmake_checksum_drift(self) -> None:
        path = self.root / "linux/CMakeLists.txt"
        path.write_text(path.read_text(encoding="utf-8").replace("9fe4d6f5", "0fe4d6f5"), encoding="utf-8")

        errors = CHECKER.validate(self.root)

        self.assertTrue(any("simdutf SHA-256 differs" in error for error in errors))

    def test_rejects_malformed_native_pin_and_version_url_drift(self) -> None:
        manifest = self._json("linux/packaging/native-inputs.json")
        manifest["inputs"]["simdutf"]["sha256"] = "not-a-digest"
        manifest["inputs"]["simdutf"]["url"] = "https://example.invalid/singleheader-current.zip"
        self._write_json("linux/packaging/native-inputs.json", manifest)

        errors = CHECKER.validate(self.root)

        self.assertTrue(any("simdutf.sha256" in error for error in errors))
        self.assertTrue(any("simdutf.url" in error and "declared version" in error for error in errors))

    def test_reports_missing_simdutf_fields_without_crashing(self) -> None:
        manifest = self._json("linux/packaging/native-inputs.json")
        simdutf = manifest["inputs"]["simdutf"]
        simdutf.pop("url")
        simdutf.pop("sha256")
        self._write_json("linux/packaging/native-inputs.json", manifest)

        errors = CHECKER.validate(self.root)

        self.assertTrue(any("simdutf.url" in error and "non-empty text" in error for error in errors))
        self.assertTrue(any("simdutf.sha256" in error and "lowercase full SHA-256" in error for error in errors))

    def test_accepts_benign_prose_contract_edits(self) -> None:
        native = self._json("linux/packaging/native-inputs.json")
        native["refreshContract"] = {"rules": ["Reworded maintainer guidance."]}
        native["inputs"]["simdutf"]["provenance"] = "Reviewed release evidence."
        self._write_json("linux/packaging/native-inputs.json", native)

        self.assertEqual([], CHECKER.validate(self.root))


    def test_rejects_an_unhosted_wakelock_lock_entry(self) -> None:
        lock = self.root / "pubspec.lock"
        text = lock.read_text(encoding="utf-8")
        start = text.index("  wakelock_plus:\n")
        end = text.index("  wakelock_plus_platform_interface:\n", start)
        lock.write_text(text[:start] + text[start:end].replace("source: hosted", "source: path") + text[end:], encoding="utf-8")
        self.assertTrue(any("wakelock_plus must resolve from pub.dev" in error for error in CHECKER.validate(self.root)))


if __name__ == "__main__":
    unittest.main()
