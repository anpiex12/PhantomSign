# SPDX-License-Identifier: GPL-2.0-or-later
"""Reads `xcrun simctl list devices available --json` from stdin and prints the
UDID of the best iPhone simulator: newest iOS runtime, preferring a standard
6.1-inch model (same screen size as the iPhone 15)."""
import json
import re
import sys


def runtime_version(runtime_id: str) -> tuple:
    match = re.search(r"iOS-(\d+)-(\d+)", runtime_id)
    return (int(match.group(1)), int(match.group(2))) if match else (0, 0)


def model_preference(name: str) -> int:
    if re.fullmatch(r"iPhone \d+", name):
        return 3  # e.g. "iPhone 16": same size class as the iPhone 15
    if re.fullmatch(r"iPhone \d+ Pro", name):
        return 2
    if "SE" in name or "mini" in name:
        return 0
    return 1


def main() -> int:
    data = json.load(sys.stdin)
    candidates = []
    for runtime_id, devices in data.get("devices", {}).items():
        if "iOS" not in runtime_id:
            continue
        for device in devices:
            name = device.get("name", "")
            if not name.startswith("iPhone") or not device.get("isAvailable", True):
                continue
            candidates.append((runtime_version(runtime_id), model_preference(name), name, device["udid"]))
    if not candidates:
        print("error: no available iPhone simulator found", file=sys.stderr)
        return 1
    candidates.sort(reverse=True)
    best = candidates[0]
    print(f"Selected {best[2]} (iOS {best[0][0]}.{best[0][1]})", file=sys.stderr)
    print(best[3])
    return 0


if __name__ == "__main__":
    sys.exit(main())
