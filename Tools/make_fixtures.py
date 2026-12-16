#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Generates the sample APKs used by the PhantomSignKit unit tests.

The files contain no executable app code: only the structures PhantomSign
reads (ZIP, binary AndroidManifest.xml, resources.arsc, APK Signing Block).
Output is deterministic, so re-running the script produces identical files.

Usage:  python3 Tools/make_fixtures.py [output_dir]
Default output: Packages/PhantomSignKit/Tests/PSFixtures/Files
"""

from __future__ import annotations

import hashlib
import os
import struct
import sys
import zlib
from pathlib import Path

ANDROID_NS = "http://schemas.android.com/apk/res/android"

# android.R.attr IDs (public framework attributes)
ATTR_IDS = {
    "label": 0x01010001,
    "name": 0x01010003,
    "permission": 0x01010006,
    "debuggable": 0x0101000F,
    "exported": 0x01010010,
    "value": 0x01010024,
    "minSdkVersion": 0x0101020C,
    "versionCode": 0x0101021B,
    "versionName": 0x0101021C,
    "targetSdkVersion": 0x01010270,
    "testOnly": 0x01010272,
    "allowBackup": 0x01010280,
    "required": 0x0101028E,
    "usesCleartextTraffic": 0x010104EC,
    "compileSdkVersion": 0x01010572,
}

TYPE_REFERENCE = 0x01
TYPE_STRING = 0x03
TYPE_INT_DEC = 0x10
TYPE_BOOLEAN = 0x12

# A fixed, fake certificate blob (not a real X.509 certificate). The tests only
# need stable bytes whose SHA-256 fingerprint is known.
FAKE_CERT = b"0\x82PhantomSign test certificate CN=Phantom Fixture, O=PhantomSign Tests" + bytes(range(32))


# --------------------------------------------------------------------------
# String pool
# --------------------------------------------------------------------------

def string_pool(strings: list[str], utf8: bool) -> bytes:
    data = bytearray()
    offsets = []
    for value in strings:
        offsets.append(len(data))
        if utf8:
            encoded = value.encode("utf-8")
            utf16_len = len(value.encode("utf-16-le")) // 2
            data += _len8(utf16_len) + _len8(len(encoded)) + encoded + b"\x00"
        else:
            encoded = value.encode("utf-16-le")
            units = len(encoded) // 2
            if units > 0x7FFF:
                data += struct.pack("<HH", 0x8000 | (units >> 16), units & 0xFFFF)
            else:
                data += struct.pack("<H", units)
            data += encoded + b"\x00\x00"
    while len(data) % 4:
        data += b"\x00"
    header_size = 28
    strings_start = header_size + 4 * len(strings)
    size = strings_start + len(data)
    flags = 0x100 if utf8 else 0
    header = struct.pack("<HHIIIIII", 0x0001, header_size, size, len(strings), 0, flags, strings_start, 0)
    return header + b"".join(struct.pack("<I", o) for o in offsets) + bytes(data)


def _len8(value: int) -> bytes:
    if value > 0x7F:
        return bytes([0x80 | (value >> 8), value & 0xFF])
    return bytes([value])


# --------------------------------------------------------------------------
# Binary XML
# --------------------------------------------------------------------------

class Element:
    def __init__(self, name: str, attrs: list[tuple] | None = None, children: list["Element"] | None = None):
        # attrs: (namespace or None, name, type, value)
        self.name = name
        self.attrs = attrs or []
        self.children = children or []


def a(name, kind, value, ns=ANDROID_NS):
    return (ns, name, kind, value)


def encode_axml(root: Element, utf8: bool = False) -> bytes:
    # Attribute names with a resource ID must come first, in resource-map order.
    attr_names: list[str] = []
    other: list[str] = []

    def collect(element: Element):
        for ns, name, kind, value in element.attrs:
            if ns == ANDROID_NS and name in ATTR_IDS:
                if name not in attr_names:
                    attr_names.append(name)
            else:
                if name not in other:
                    other.append(name)
            if ns and ns not in other:
                other.append(ns)
            if kind == TYPE_STRING and value not in other:
                other.append(value)
        if element.name not in other:
            other.append(element.name)
        for child in element.children:
            collect(child)

    collect(root)
    for extra in ("android", ANDROID_NS):
        if extra not in other:
            other.append(extra)
    strings = attr_names + [s for s in other if s not in attr_names]
    index = {s: i for i, s in enumerate(strings)}

    chunks = bytearray()
    chunks += string_pool(strings, utf8)
    res_ids = b"".join(struct.pack("<I", ATTR_IDS[n]) for n in attr_names)
    chunks += struct.pack("<HHI", 0x0180, 8, 8 + len(res_ids)) + res_ids

    no = 0xFFFFFFFF
    chunks += struct.pack("<HHIIIII", 0x0100, 16, 24, 1, no, index["android"], index[ANDROID_NS])

    def emit(element: Element, line: int):
        nonlocal chunks
        attrs = bytearray()
        for ns, name, kind, value in element.attrs:
            ns_index = index[ns] if ns else no
            if kind == TYPE_STRING:
                raw, data = index[value], index[value]
            elif kind == TYPE_BOOLEAN:
                raw, data = no, 0xFFFFFFFF if value else 0
            else:
                raw, data = no, value & 0xFFFFFFFF
            attrs += struct.pack("<IIIHBBI", ns_index, index[name], raw, 8, 0, kind, data)
        body = struct.pack("<IIHHHHHH", no, index[element.name], 20, 20, len(element.attrs), 0, 0, 0)
        size = 16 + len(body) + len(attrs)
        chunks += struct.pack("<HHIII", 0x0102, 16, size, line, no) + body + attrs
        for child in element.children:
            emit(child, line + 1)
        chunks += struct.pack("<HHIIIII", 0x0103, 16, 24, line, no, no, index[element.name])

    emit(root, 2)
    chunks += struct.pack("<HHIIIII", 0x0101, 16, 24, 99, no, index["android"], index[ANDROID_NS])
    return struct.pack("<HHI", 0x0003, 8, 8 + len(chunks)) + bytes(chunks)


# --------------------------------------------------------------------------
# resources.arsc (one package 0x7f, one type "string", one entry with two configs)
# --------------------------------------------------------------------------

def encode_arsc(values_by_locale: list[tuple[str, str]], utf8: bool = False) -> bytes:
    """values_by_locale: [(locale, text)] where locale "" is the default.
    Locales are written in the given order (put a non-default first to test preference)."""
    global_strings = string_pool([text for _, text in values_by_locale], utf8)
    type_strings = string_pool(["string"], utf8)
    key_strings = string_pool(["app_name"], utf8)

    type_spec = struct.pack("<HHIBBHI", 0x0202, 16, 16 + 4, 1, 0, 0, 1) + struct.pack("<I", 0)

    type_chunks = bytearray()
    for string_index, (locale, _) in enumerate(values_by_locale):
        config = bytearray(64)
        struct.pack_into("<I", config, 0, 64)
        if locale:
            config[8:10] = locale.encode("ascii")[:2]
        header_size = 20 + len(config)
        offsets = struct.pack("<I", 0)
        entries_start = header_size + len(offsets)
        entry = struct.pack("<HHI", 8, 0, 0) + struct.pack("<HBBI", 8, 0, TYPE_STRING, string_index)
        size = entries_start + len(entry)
        type_chunks += struct.pack("<HHIBBHII", 0x0201, header_size, size, 1, 0, 0, 1, entries_start)
        type_chunks += bytes(config) + offsets + entry

    package_header_size = 288
    name = "com.example.phantomfixture".encode("utf-16-le").ljust(256, b"\x00")
    type_strings_offset = package_header_size
    key_strings_offset = type_strings_offset + len(type_strings)
    body = type_strings + key_strings + type_spec + bytes(type_chunks)
    package = struct.pack("<HHII", 0x0200, package_header_size, package_header_size + len(body), 0x7F)
    package += name + struct.pack("<IIIII", type_strings_offset, 1, key_strings_offset, 1, 0)
    assert len(package) == package_header_size
    package += body

    content = global_strings + package
    return struct.pack("<HHII", 0x0002, 12, 12 + len(content), 1) + content


# --------------------------------------------------------------------------
# ZIP writer (stored / deflated, optional APK Signing Block, optional ZIP64 end records)
# --------------------------------------------------------------------------

def make_zip(entries: list[tuple[str, bytes, bool]], signing_block: bytes | None = None, zip64: bool = False) -> bytes:
    """entries: (name, data, deflate)"""
    out = bytearray()
    central = bytearray()
    for name, data, deflate in entries:
        name_bytes = name.encode("utf-8")
        crc = zlib.crc32(data) & 0xFFFFFFFF
        if deflate:
            compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
            payload = compressor.compress(data) + compressor.flush()
            method = 8
        else:
            payload = data
            method = 0
        offset = len(out)
        out += struct.pack("<IHHHHHIIIHH", 0x04034B50, 20, 0x0800, method, 0, 0x21, crc,
                           len(payload), len(data), len(name_bytes), 0) + name_bytes + payload
        central += struct.pack("<IHHHHHHIIIHHHHHII", 0x02014B50, 0x0314, 20, 0x0800, method, 0, 0x21, crc,
                               len(payload), len(data), len(name_bytes), 0, 0, 0, 0, 0o100644 << 16, offset)
        central += name_bytes
    if signing_block:
        out += signing_block
    cd_offset = len(out)
    out += central
    count = len(entries)
    if zip64:
        zip64_end_offset = len(out)
        out += struct.pack("<IQHHIIQQQQ", 0x06064B50, 44, 45, 45, 0, 0, count, count, len(central), cd_offset)
        out += struct.pack("<IIQI", 0x07064B50, 0, zip64_end_offset, 1)
        out += struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, 0xFFFF, 0xFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0)
    else:
        out += struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, count, count, len(central), cd_offset, 0)
    return bytes(out)


def signing_block(cert: bytes) -> bytes:
    def lp(data: bytes) -> bytes:
        return struct.pack("<I", len(data)) + data

    digests = lp(b"")
    certificates = lp(lp(cert))
    attributes = lp(b"")
    signed_data = digests + certificates + attributes
    signer = lp(signed_data) + lp(b"") + lp(b"")  # signed data, signatures, public key
    value = lp(lp(signer))
    pair = struct.pack("<QI", 4 + len(value), 0x7109871A) + value
    size = len(pair) + 8 + 16
    return struct.pack("<Q", size) + pair + struct.pack("<Q", size) + b"APK Sig Block 42"


# --------------------------------------------------------------------------
# Fixtures
# --------------------------------------------------------------------------

def basic_manifest() -> Element:
    return Element("manifest", [
        a("versionCode", TYPE_INT_DEC, 42),
        a("versionName", TYPE_STRING, "1.2.3"),
        a("compileSdkVersion", TYPE_INT_DEC, 34),
        (None, "package", TYPE_STRING, "com.example.phantomfixture"),
    ], [
        Element("uses-sdk", [a("minSdkVersion", TYPE_INT_DEC, 24), a("targetSdkVersion", TYPE_INT_DEC, 34)]),
        Element("uses-permission", [a("name", TYPE_STRING, "android.permission.INTERNET")]),
        Element("uses-permission", [a("name", TYPE_STRING, "android.permission.CAMERA")]),
        Element("uses-permission", [a("name", TYPE_STRING, "android.permission.READ_SMS")]),
        Element("uses-permission", [a("name", TYPE_STRING, "android.permission.INTERNET")]),
        Element("uses-feature", [a("name", TYPE_STRING, "android.hardware.camera"), a("required", TYPE_BOOLEAN, False)]),
        Element("application", [a("label", TYPE_REFERENCE, 0x7F010000), a("allowBackup", TYPE_BOOLEAN, False)], [
            Element("activity", [a("name", TYPE_STRING, ".MainActivity"), a("exported", TYPE_BOOLEAN, True)], [
                Element("intent-filter", [], [
                    Element("action", [a("name", TYPE_STRING, "android.intent.action.MAIN")]),
                    Element("category", [a("name", TYPE_STRING, "android.intent.category.LAUNCHER")]),
                ]),
            ]),
            Element("service", [a("name", TYPE_STRING, "com.example.phantomfixture.SyncService"),
                                a("exported", TYPE_BOOLEAN, False)]),
            Element("receiver", [a("name", TYPE_STRING, "BootReceiver")], [
                Element("intent-filter", [], [
                    Element("action", [a("name", TYPE_STRING, "android.intent.action.BOOT_COMPLETED")]),
                ]),
            ]),
            Element("meta-data", [a("name", TYPE_STRING, "com.google.android.gms.version"),
                                  a("value", TYPE_INT_DEC, 12451000)]),
        ]),
    ])


def debug_manifest() -> Element:
    return Element("manifest", [
        a("versionCode", TYPE_INT_DEC, 7),
        a("versionName", TYPE_STRING, "0.1-dev ✓"),
        (None, "package", TYPE_STRING, "org.example.debugfixture"),
    ], [
        Element("uses-sdk", [a("minSdkVersion", TYPE_INT_DEC, 16), a("targetSdkVersion", TYPE_INT_DEC, 22)]),
        Element("application", [
            a("label", TYPE_STRING, "Debug Fixture ✓"),
            a("debuggable", TYPE_BOOLEAN, True),
            a("testOnly", TYPE_BOOLEAN, True),
            a("usesCleartextTraffic", TYPE_BOOLEAN, True),
        ]),
    ])


def split_manifest() -> Element:
    return Element("manifest", [
        a("versionCode", TYPE_INT_DEC, 42),
        (None, "package", TYPE_STRING, "com.example.phantomfixture"),
        (None, "split", TYPE_STRING, "config.arm64_v8a"),
    ], [Element("application", [])])


def build(out_dir: Path) -> dict[str, bytes]:
    files: dict[str, bytes] = {}
    dex = b"dex\n035\x00" + bytes(64)
    native = b"\x7fELF" + bytes(60)

    basic_entries = [
        ("AndroidManifest.xml", encode_axml(basic_manifest()), True),
        ("classes.dex", dex, True),
        ("classes2.dex", dex, True),
        ("resources.arsc", encode_arsc([("de", "Phantom Testdatei"), ("", "Phantom Fixture")]), False),
        ("lib/arm64-v8a/libfixture.so", native, True),
        ("lib/x86_64/libfixture.so", native, True),
        ("res/raw/readme.txt", b"PhantomSign fixture\n", True),
    ]
    files["basic.apk"] = make_zip(basic_entries, signing_block(FAKE_CERT))
    files["zip64.apk"] = make_zip(basic_entries, signing_block(FAKE_CERT), zip64=True)
    files["truncated.apk"] = files["basic.apk"][: len(files["basic.apk"]) // 2]

    files["utf8-debug.apk"] = make_zip([
        ("AndroidManifest.xml", encode_axml(debug_manifest(), utf8=True), True),
        ("classes.dex", dex, False),
        ("META-INF/MANIFEST.MF", b"Manifest-Version: 1.0\r\n\r\n", True),
        ("META-INF/CERT.SF", b"Signature-Version: 1.0\r\n\r\n", True),
        ("META-INF/CERT.RSA", b"\x30\x00", False),
    ])

    files["traversal.apk"] = make_zip([
        ("AndroidManifest.xml", encode_axml(split_manifest()), True),
        ("../evil.txt", b"outside", False),
        ("assets/data.bin", b"one", False),
        ("assets/data.bin", b"two", False),
    ])

    files["split.apk"] = make_zip([
        ("AndroidManifest.xml", encode_axml(split_manifest()), True),
        ("lib/arm64-v8a/libfixture.so", native, True),
    ], signing_block(FAKE_CERT))

    files["bundle.xapk"] = make_zip([
        ("manifest.json", b'{"package_name":"com.example.phantomfixture"}', True),
        ("com.example.phantomfixture.apk", files["basic.apk"], False),
        ("config.arm64_v8a.apk", files["split.apk"], False),
    ])

    files["plain.zip"] = make_zip([("hello.txt", b"Hello\n", True)])
    files["not-a-zip.apk"] = b"This is a text file pretending to be an APK.\n"

    out_dir.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (out_dir / name).write_bytes(data)
    return files


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "Packages/PhantomSignKit/Tests/PSFixtures/Files"
    files = build(out_dir)
    for name in sorted(files):
        print(f"{name:18} {len(files[name]):7d} bytes  sha256={hashlib.sha256(files[name]).hexdigest()}")
    cert_fp = hashlib.sha256(FAKE_CERT).hexdigest().upper()
    print("certificate SHA-256:", ":".join(cert_fp[i:i + 2] for i in range(0, 64, 2)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
