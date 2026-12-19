"""Exercise Claude Desktop APT signature handling with real local GPG signatures."""

import hashlib
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/update-claude-desktop.yml"
STEP_NAME = "Verify signed APT metadata and resolve release"


def release_step():
    lines = WORKFLOW.read_text().splitlines()
    start = lines.index(f"      - name: {STEP_NAME}")
    run = next(i for i in range(start + 1, len(lines)) if lines[i] == "        run: |")
    end = next(
        (
            i
            for i in range(run + 1, len(lines))
            if lines[i].startswith("      - name: ")
        ),
        len(lines),
    )
    return "\n".join(line[10:] for line in lines[run + 1 : end]) + "\n"


class ClaudeAptSignatureTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)
        self.fixtures = self.directory / "fixtures"
        self.fixtures.mkdir()
        home = self.directory / "gnupg"
        home.mkdir(mode=0o700)
        self.env = os.environ | {"GNUPGHOME": str(home)}
        self.gpg(
            "--quick-generate-key",
            "Updater Test <test@example.invalid>",
            "ed25519",
            "sign",
            "0",
        )
        fingerprint = (
            subprocess.run(
                ["gpg", "--batch", "--with-colons", "--list-keys"],
                check=True,
                capture_output=True,
                text=True,
                env=self.env,
            )
            .stdout.split("fpr:::::::::")[1]
            .split(":")[0]
        )
        (self.fixtures / "key.asc").write_bytes(
            subprocess.run(
                ["gpg", "--batch", "--armor", "--export", fingerprint],
                check=True,
                capture_output=True,
                env=self.env,
            ).stdout
        )
        packages = (
            "Package: claude-desktop\n"
            "Version: 1.2.3\n"
            "Architecture: amd64\n"
            "Filename: pool/main/c/claude-desktop/claude-desktop_1.2.3_amd64.deb\n"
            f"SHA256: {'a' * 64}\n"
        ).encode()
        (self.fixtures / "Packages").write_bytes(packages)
        release = (
            "Date: Sat, 19 Dec 2026 00:05:47 +0000\n"
            "SHA256:\n"
            f" {hashlib.sha256(packages).hexdigest()} {len(packages)} main/binary-amd64/Packages\n"
        )
        (self.fixtures / "Release").write_text(release)
        self.gpg(
            "--clear-sign",
            "--output",
            str(self.fixtures / "InRelease"),
            str(self.fixtures / "Release"),
        )
        self.gpg(
            "--detach-sign",
            "--armor",
            "--output",
            str(self.fixtures / "Release.gpg"),
            str(self.fixtures / "Release"),
        )
        self.env |= {
            "APT_ROOT": "https://fixture.invalid/claude-desktop/apt/stable",
            "EXPECTED_FINGERPRINT": fingerprint,
            "FIXTURES": str(self.fixtures),
            "GITHUB_OUTPUT": str(self.directory / "output"),
            "INLINE_STATUS": "200",
            "REQUESTED_VERSION": "",
        }
        curl = self.directory / "curl"
        curl.write_text(
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            "output= status=0\n"
            "for ((i=1; i<=$#; i++)); do\n"
            "  case ${!i} in\n"
            "    --output) ((i+=1)); output=${!i} ;;\n"
            "    --write-out) status=1; ((i+=1)) ;;\n"
            "  esac\n"
            "done\n"
            "name=${!#}; name=${name##*/}\n"
            "if [[ $name == InRelease && $INLINE_STATUS == 404 ]]; then\n"
            '  : > "$output"; printf 404; exit 0\n'
            "fi\n"
            'cp "$FIXTURES/$name" "$output"\n'
            "if (( status )); then printf 200; fi\n"
        )
        curl.chmod(0o755)
        self.env["PATH"] = str(self.directory) + os.pathsep + self.env["PATH"]

    def gpg(self, *args):
        subprocess.run(
            [
                "gpg",
                "--batch",
                "--yes",
                "--pinentry-mode",
                "loopback",
                "--passphrase",
                "",
                *args,
            ],
            check=True,
            capture_output=True,
            env=self.env,
        )

    def run_release(self):
        return subprocess.run(
            ["bash", "-c", release_step()],
            check=False,
            capture_output=True,
            text=True,
            env=self.env,
        )

    def test_valid_inline_signature(self):
        result = self.run_release()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("version=1.2.3\n", Path(self.env["GITHUB_OUTPUT"]).read_text())

    def test_bad_inline_signature_accepts_matching_detached_release(self):
        inline = self.fixtures / "InRelease"
        release = self.fixtures / "Release"
        inline.write_bytes(inline.read_bytes().replace(b"Date: Sat", b"Date: Sun", 1))
        release.write_bytes(release.read_bytes().replace(b"Date: Sat", b"Date: Sun", 1))
        self.gpg(
            "--detach-sign",
            "--armor",
            "--output",
            str(self.fixtures / "Release.gpg"),
            str(release),
        )
        result = self.run_release()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Invalid InRelease signature", result.stdout)
        self.assertIn("version=1.2.3\n", Path(self.env["GITHUB_OUTPUT"]).read_text())

    def test_bad_inline_signature_rejects_different_release(self):
        inline = self.fixtures / "InRelease"
        inline.write_bytes(inline.read_bytes().replace(b"Date: Sat", b"Date: Sun", 1))
        result = self.run_release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(
            "InRelease conflicts with independently signed Release", result.stdout
        )
        self.assertFalse(Path(self.env["GITHUB_OUTPUT"]).exists())

    def test_bad_detached_signature_is_rejected(self):
        self.env["INLINE_STATUS"] = "404"
        release = self.fixtures / "Release"
        release.write_bytes(release.read_bytes().replace(b"Date: Sat", b"Date: Sun", 1))
        result = self.run_release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("BAD signature", result.stderr)
        self.assertFalse(Path(self.env["GITHUB_OUTPUT"]).exists())

    def test_missing_inline_uses_valid_detached_release(self):
        self.env["INLINE_STATUS"] = "404"
        result = self.run_release()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("version=1.2.3\n", Path(self.env["GITHUB_OUTPUT"]).read_text())


if __name__ == "__main__":
    unittest.main()
