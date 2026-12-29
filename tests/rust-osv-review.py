"""Negative controls for reviewed OSV findings in a mixed-language repository."""

from copy import deepcopy
from datetime import date
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "rust/osv-review.py"
review = runpy.run_path(str(SCRIPT))["review"]


class ReviewTests(unittest.TestCase):
    def setUp(self):
        pkg = {"name": "fixture", "version": "1.0.0", "ecosystem": "crates.io"}
        self.advisory = {"id": "RUSTSEC-TEST", "affected": [
            {"package": pkg.copy(), "database_specific": {"informational": "unmaintained"}}]}
        self.item = {"package": pkg.copy(), "licenses": ["Zlib"],
                     "license_violations": ["Zlib"], "vulnerabilities": [self.advisory]}
        self.report = {"results": [{"source": {"path": str(Path("Cargo.lock").resolve())},
                                    "packages": [self.item]}]}
        release = {"name": "fixture", "version": "1.0.0", "checksum": "digest"}
        self.lock = {"package": [release.copy()]}
        self.policy = {"license": [{**release, "spdx": "Zlib"}],
                       "maintenance": [{**release, "id": "RUSTSEC-TEST", "expires": date(2027, 3, 4)}]}
        self.deny = {"licenses": {"allow": ["Zlib"]}}
        self.source = Path("Cargo.lock").resolve()
        self.expected = {self.source: {("crates.io", "fixture", "1.0.0"): release}}

    def check(self, today=date(2026, 12, 4)):
        return review(self.report, self.policy, self.deny, self.expected, today, "licenses")

    def test_missing_npm_source_or_package(self):
        npm = Path("browser/package-lock.json").resolve()
        self.expected[npm] = {("npm", "module", "1.0.0"): {}}
        with self.assertRaises(ValueError):
            self.check()
        self.report["results"].append({"source": {"path": str(npm)}, "packages": []})
        with self.assertRaises(ValueError):
            self.check()

    def test_missing_license_evidence(self):
        self.item.pop("license_violations")
        self.item["licenses"] = []
        with self.assertRaises(ValueError):
            self.check()

    def test_approved_and_expiration(self):
        self.assertEqual(self.check(), 2)
        with self.assertRaises(ValueError):
            self.check(date(2027, 3, 4))

    def test_release_identity(self):
        for field, replacement in (("version", "1.0.1"), ("name", "other"), ("ecosystem", "npm")):
            with self.subTest(field=field):
                old = self.item["package"][field]
                self.item["package"][field] = replacement
                with self.assertRaises(ValueError):
                    self.check()
                self.item["package"][field] = old
        self.expected[self.source][("crates.io", "fixture", "1.0.0")]["checksum"] = "changed"
        with self.assertRaises(ValueError):
            self.check()

    def test_new_advisory_and_changed_severity(self):
        self.item["vulnerabilities"].append({**deepcopy(self.advisory), "id": "NEW-ADVISORY"})
        with self.assertRaises(ValueError):
            self.check()
        self.item["vulnerabilities"].pop()
        self.advisory["affected"][0]["database_specific"]["cvss"] = "reported"
        with self.assertRaises(ValueError):
            self.check()

    def test_license_drift_and_missing_inventory(self):
        self.item["licenses"] = ["unexpected"]
        with self.assertRaises(ValueError):
            self.check()

        self.report["results"] = []
        with self.assertRaises(ValueError):
            self.check()

    def test_scanner_errors_and_missing_inputs(self):
        with tempfile.TemporaryDirectory() as directory:
            def run(status):
                return subprocess.run([sys.executable, str(SCRIPT), "raw.json", status, "deny.toml", "licenses"],
                                      cwd=directory, capture_output=True, text=True)

            error = run("127")
            self.assertNotEqual(error.returncode, 0)
            self.assertIn("OSV scanner failed with status 127", error.stderr)
            self.assertNotEqual(run("0").returncode, 0)
            root = Path(directory)
            subprocess.run(["git", "init", "-q"], cwd=root, check=True)
            (root / "Cargo.lock").write_text("package = []")
            (root / "full-lint-rust-osv.toml").write_text("")
            (root / "deny.toml").write_text("[licenses]\nallow = []")
            (root / "raw.json").write_text('{"results":[{"source":{"path":"Cargo.lock"},"packages":[]}]}')
            error = run("1")
            self.assertNotEqual(error.returncode, 0)
            self.assertIn("without a reported finding", error.stderr)



if __name__ == "__main__":
    unittest.main()
