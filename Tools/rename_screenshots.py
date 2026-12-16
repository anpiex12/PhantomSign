# SPDX-License-Identifier: GPL-2.0-or-later
"""Copies screenshots exported by `xcresulttool export attachments` into a
folder with readable names such as 01-Home.png.

Usage: python3 rename_screenshots.py <raw-export-dir> <output-dir>
"""
import json
import pathlib
import shutil
import sys


def main() -> int:
    raw = pathlib.Path(sys.argv[1])
    out = pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    manifest_path = raw / "manifest.json"
    copied = 0

    if manifest_path.exists():
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        for test in manifest:
            for attachment in test.get("attachments", []):
                exported = raw / attachment.get("exportedFileName", "")
                if not exported.is_file() or exported.suffix.lower() not in (".png", ".jpg", ".jpeg", ".heic"):
                    continue
                suggested = attachment.get("suggestedHumanReadableName") or exported.name
                # Xcode appends "_<index>_<UUID>" to the attachment name.
                base = suggested.rsplit(".", 1)[0].split("_", 1)[0] or exported.stem
                target = out / f"{base}{exported.suffix.lower()}"
                counter = 2
                while target.exists():
                    target = out / f"{base}-{counter}{exported.suffix.lower()}"
                    counter += 1
                shutil.copy2(exported, target)
                copied += 1
    else:
        for image in sorted(raw.glob("*.png")):
            shutil.copy2(image, out / image.name)
            copied += 1

    print(f"Exported {copied} screenshot(s) to {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
