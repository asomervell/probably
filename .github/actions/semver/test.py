#!/usr/bin/env python3
"""Run the actual composite-action shell under GitHub's strict shell flags."""
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest

ACTION = Path(__file__).with_name("action.yml")
SCRIPT = textwrap.dedent(ACTION.read_text().split("      run: |\n", 1)[1])


class SemanticVersionTest(unittest.TestCase):
    def run_action(self, tags=(), message="docs: initial", event="workflow_dispatch"):
        with tempfile.TemporaryDirectory() as temp:
            repo = Path(temp)
            def git(*args):
                return subprocess.run(["git", *args], cwd=repo, check=True,
                                      capture_output=True, text=True)
            git("init", "--template=", "-b", "main")
            git("config", "user.name", "Fixture")
            git("config", "user.email", "fixture@example.test")
            git("commit", "--allow-empty", "-m", "docs: fixture base")
            for tag in tags:
                git("tag", tag)
            git("commit", "--allow-empty", "-m", message)
            # Exercise tag publishing without contacting GitHub.
            if event == "push":
                remote = repo / "remote.git"
                git("init", "--bare", "--template=", str(remote))
                git("remote", "add", "origin", str(remote))
            output = repo / "outputs"
            script = SCRIPT.replace("${{ inputs.event_name }}", event).replace(
                "${{ inputs.ref }}", "refs/heads/main")
            result = subprocess.run(["bash", "--noprofile", "--norc", "-e",
                                     "-o", "pipefail", "-c", script], cwd=repo,
                                    env={**os.environ, "GITHUB_OUTPUT": str(output)},
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            return dict(line.split("=", 1) for line in output.read_text().splitlines())

    def test_no_tags(self):
        self.assertTrue(self.run_action()["version"].startswith("v0.1.0-"))

    def test_only_prerelease_tags(self):
        self.assertTrue(self.run_action(["v0.1.0-20260101-abcdef0"])["version"].startswith("v0.1.0-"))

    def test_latest_semantic_tag_and_scoped_fix(self):
        result = self.run_action(["v1.2.0", "v1.10.0", "v99.0.0-preview"], "fix(auth): reject shared signing keys", "push")
        self.assertEqual(result["version"], "v1.10.1")
        self.assertEqual(result["is_release"], "true")

    def test_scoped_feature(self):
        self.assertEqual(self.run_action(["v1.2.3"], "feat(api): add endpoint", "push")["version"], "v1.3.0")

    def test_scoped_breaking_change(self):
        self.assertEqual(self.run_action(["v1.2.3"], "fix(auth)!: require explicit credentials", "push")["version"], "v2.0.0")

    def test_unscoped_fix_still_works(self):
        self.assertEqual(self.run_action(["v1.2.3"], "fix: correct behavior", "push")["version"], "v1.2.4")


if __name__ == "__main__":
    unittest.main()
