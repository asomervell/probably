#!/usr/bin/env python3
"""Check secret generation, privacy and non-destructive local configuration."""
import hashlib
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class LocalSetupTest(unittest.TestCase):
    def create_fixture(self, directory):
        root = Path(directory)
        (root / "scripts").mkdir()
        shutil.copyfile(ROOT / "scripts/setup-env.sh", root / "scripts/setup-env.sh")
        shutil.copyfile(ROOT / ".env.example", root / ".env.example")
        return root

    def run_setup(self, root):
        return subprocess.run(["sh", str(root / "scripts/setup-env.sh")],
                              capture_output=True, text=True)

    def test_unique_private_secrets_without_overwriting_existing_configuration(self):
        with tempfile.TemporaryDirectory() as first, tempfile.TemporaryDirectory() as second:
            roots = [self.create_fixture(first), self.create_fixture(second)]
            generated = []
            for root in roots:
                result = self.run_setup(root)
                self.assertEqual(result.returncode, 0, result.stderr)
                path = root / ".env"
                values = dict(line.split("=", 1) for line in path.read_text().splitlines()
                              if line and not line.startswith("#"))
                self.assertTrue(re.fullmatch(r"[a-f0-9]{48}", values["POSTGRES_PASSWORD"]))
                self.assertTrue(re.fullmatch(r"[a-f0-9]{64}", values["SESSION_SECRET"]))
                self.assertEqual(values["POSTGRES_PASSWORD"], values["PGPASSWORD"])
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
                self.assertNotIn(values["SESSION_SECRET"], result.stdout + result.stderr)
                generated.append(values)
                before = hashlib.sha256(path.read_bytes()).digest()
                self.assertEqual(self.run_setup(root).returncode, 0)
                self.assertEqual(before, hashlib.sha256(path.read_bytes()).digest())
            self.assertNotEqual(generated[0]["SESSION_SECRET"], generated[1]["SESSION_SECRET"])
            self.assertNotEqual(generated[0]["POSTGRES_PASSWORD"], generated[1]["POSTGRES_PASSWORD"])

    def test_symlink_is_not_followed(self):
        with tempfile.TemporaryDirectory() as directory:
            root = self.create_fixture(directory)
            target = root / "private-existing-file"
            target.write_text("existing configuration")
            (root / ".env").symlink_to(target)
            self.assertNotEqual(self.run_setup(root).returncode, 0)
            self.assertEqual(target.read_text(), "existing configuration")


if __name__ == "__main__":
    unittest.main()
