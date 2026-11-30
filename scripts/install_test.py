#!/usr/bin/env python3
"""Test installer updates and launcher behavior without downloads or a real build."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class InstallerTest(unittest.TestCase):
    def test_launcher_paths_and_arguments_and_dirty_checkout_protection(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            checkout = root / "checkout's $literal path"
            checkout.mkdir()
            (checkout / "scripts").mkdir()
            for relative in ["scripts/setup-env.sh", ".env.example", ".gitignore"]:
                shutil.copyfile(ROOT / relative, checkout / relative)
            def git(*args):
                return subprocess.run(["/usr/bin/git", *args], cwd=checkout, check=True,
                                      capture_output=True, text=True)
            git("init", "--template=", "-b", "main")
            git("config", "user.name", "Fixture")
            git("config", "user.email", "fixture@example.test")
            git("remote", "add", "origin", "https://github.com/asomervell/probably.git")
            git("add", ".env.example", ".gitignore", "scripts/setup-env.sh")
            git("commit", "-m", "fixture")
            mocks = root / "mock-bin"
            mocks.mkdir()
            (mocks / "git").write_text('#!/bin/sh\ncase "${3:-}" in fetch|merge) exit 0;; esac\nexec /usr/bin/git "$@"\n')
            (mocks / "go").write_text('''#!/bin/sh
cat > probably-server <<'SERVER'
#!/bin/sh
printf '%s\\n' "$PWD"
printf '%s\\n' "$@"
SERVER
chmod +x probably-server
''')
            for tool in mocks.iterdir():
                tool.chmod(0o755)
            bindir = root / "user bin"
            env = {**os.environ, "PATH": str(mocks) + ":" + os.environ["PATH"],
                   "PROBABLY_INSTALL_DIR": str(checkout), "PROBABLY_BIN_DIR": str(bindir)}
            def install():
                return subprocess.run(["sh", str(ROOT / "install.sh")], env=env,
                                      capture_output=True, text=True)
            result = install()
            self.assertEqual(result.returncode, 0, result.stderr)
            launcher = bindir / "probably"
            args = ["two words", "literal$(touch SHOULD_NOT_EXIST)"]
            run = subprocess.run([str(launcher), *args], cwd=root, capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertEqual(run.stdout.splitlines(), [str(checkout), *args])
            self.assertFalse((checkout / "SHOULD_NOT_EXIST").exists())
            before = hashlib.sha256((checkout / ".env").read_bytes()).digest()
            self.assertEqual(install().returncode, 0)
            self.assertEqual(before, hashlib.sha256((checkout / ".env").read_bytes()).digest())
            (checkout / "scripts/setup-env.sh").write_text("local work\n")
            self.assertNotEqual(install().returncode, 0)
            self.assertEqual((checkout / "scripts/setup-env.sh").read_text(), "local work\n")


if __name__ == "__main__":
    unittest.main()
