# SPDX-License-Identifier: GPL-2.0-or-later
"""Fails if the repository contains anything that must never be published:
certificates, provisioning profiles, private keys, tokens or personal e-mail
addresses. Runs in GitHub Actions on every push and can be run locally:

    python Tools/check_repo_safety.py
"""
from __future__ import annotations

import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

FORBIDDEN_EXTENSIONS = {
    ".p12", ".pfx", ".mobileprovision", ".provisionprofile", ".cer", ".der",
    ".pem", ".key", ".p8", ".jks", ".keystore", ".ipa", ".env",
}
FORBIDDEN_NAMES = {".env", "credentials.json", "settings.local.json"}

CONTENT_PATTERNS = {
    "private key": re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    "GitHub token": re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,})\b"),
    "AWS access key": re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    "Apple app-specific password": re.compile(r"\b[a-z]{4}-[a-z]{4}-[a-z]{4}-[a-z]{4}\b"),
    "e-mail address": re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"),
}
# Addresses that are allowed to appear (public, non-personal).
ALLOWED_EMAIL = re.compile(r"(noreply@anthropic\.com|@users\.noreply\.github\.com|@example\.(com|org))$", re.I)

SKIP_DIRS = {".git", "build", "dist", "screenshots", ".build", ".swiftpm", "DerivedData", "__pycache__"}
TEXT_LIMIT = 2 * 1024 * 1024


def candidate_files() -> list[pathlib.Path]:
    """Files git would publish (tracked + untracked but not ignored), or all files outside git."""
    try:
        output = subprocess.run(
            ["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"],
            cwd=ROOT, check=True, capture_output=True,
        ).stdout
        return [ROOT / name for name in output.decode("utf-8").split("\0") if name]
    except (OSError, subprocess.CalledProcessError):
        return [
            path for path in ROOT.rglob("*")
            if path.is_file() and not any(part in SKIP_DIRS for part in path.relative_to(ROOT).parts)
        ]


def main() -> int:
    problems: list[str] = []
    for path in candidate_files():
        if not path.is_file():
            continue
        relative = path.relative_to(ROOT).as_posix()
        if path.suffix.lower() in FORBIDDEN_EXTENSIONS or path.name in FORBIDDEN_NAMES:
            problems.append(f"{relative}: file type must never be published")
            continue
        if path.stat().st_size > TEXT_LIMIT:
            continue
        data = path.read_bytes()
        if b"\0" in data[:8192]:
            continue  # binary file (e.g. PNG)
        text = data.decode("utf-8", errors="ignore")
        for label, pattern in CONTENT_PATTERNS.items():
            for match in pattern.finditer(text):
                if label == "e-mail address" and ALLOWED_EMAIL.search(match.group(0)):
                    continue
                line = text.count("\n", 0, match.start()) + 1
                problems.append(f"{relative}:{line}: possible {label}")

    if problems:
        print("Repository safety check FAILED:")
        for problem in problems:
            print("  -", problem)
        return 1
    print("Repository safety check passed: no certificates, keys, tokens or personal e-mail addresses found.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
