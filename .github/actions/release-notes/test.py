#!/usr/bin/env python3
"""Exercise first-release context and fallback generation without external tools."""
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest

ACTION = Path(__file__).with_name("action.yml").read_text()

def shell_for(step_name):
    step = ACTION.split("    - name: " + step_name + "\n", 1)[1].split("\n    - name:", 1)[0]
    return textwrap.dedent(step.split("      run: |\n", 1)[1])

class ReleaseNotesTest(unittest.TestCase):
    def test_first_and_subsequent_releases_with_literal_commit_text(self):
        for previous in [None, "v1.2.2"]:
            with self.subTest(previous=previous), tempfile.TemporaryDirectory() as temp:
                repo = Path(temp)
                def git(*args):
                    return subprocess.run(["git", *args], cwd=repo, check=True,
                                          capture_output=True, text=True)
                git("init", "--template=", "-b", "main")
                git("config", "user.name", "Fixture")
                git("config", "user.email", "fixture@example.test")
                git("commit", "--allow-empty", "-m", "docs: base")
                if previous:
                    git("tag", previous)
                subject = 'fix(auth): preserve quotes " and $(touch SHOULD_NOT_EXIST)'
                git("commit", "--allow-empty", "-m", subject)
                git("tag", "v1.2.3")
                remote = repo / "remote.git"
                git("init", "--bare", "--template=", str(remote))
                git("remote", "add", "origin", str(remote))
                output = repo / "outputs"
                env = {**os.environ, "GITHUB_OUTPUT": str(output)}
                context = shell_for("Prepare release context").replace("${{ inputs.version }}", "v1.2.3")
                r = subprocess.run(["bash", "-e", "-o", "pipefail", "-c", context], cwd=repo, env=env, capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)
                values = dict(x.split("=", 1) for x in output.read_text().splitlines())
                self.assertEqual(values["prev_tag"], previous or "")
                env.update(CURRENT_TAG=values["current_tag"], PREV_TAG=values["prev_tag"], COMMIT_REF=values["commit_ref"])
                r = subprocess.run(["bash", "-e", "-o", "pipefail", "-c", shell_for("Generate fallback release notes")], cwd=repo, env=env, capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertIn(subject, (repo / "RELEASE_NOTES.md").read_text())
                self.assertFalse((repo / "SHOULD_NOT_EXIST").exists())

if __name__ == "__main__":
    unittest.main()
