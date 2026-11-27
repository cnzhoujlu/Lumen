#!/usr/bin/env python3
"""Sanity-check the generated Xcode project without Xcode.

Verifies that every 24-hex identifier referenced in project.pbxproj is defined,
that the Sources phase lists every Swift file on disk, that the resource phase
contains the asset catalog, and that the shared scheme points at a real target.
Exits non-zero with a readable message on the first problem.
"""

from __future__ import annotations

import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT = os.path.join(ROOT, "Lumen.xcodeproj", "project.pbxproj")
SCHEME = os.path.join(ROOT, "Lumen.xcodeproj", "xcshareddata", "xcschemes", "LumenApp.xcscheme")

ID_RE = re.compile(r"\b[0-9A-F]{24}\b")
DEF_RE = re.compile(r"^\t\t([0-9A-F]{24})(?: .*)? = \{", re.MULTILINE)


def fail(message: str) -> int:
    print(f"FAIL: {message}")
    return 1


def main() -> int:
    text = open(PROJECT, encoding="utf-8").read()
    defined = set(DEF_RE.findall(text))
    referenced = set(ID_RE.findall(text)) - defined
    if referenced:
        return fail(f"{len(referenced)} dangling object ids, e.g. {sorted(referenced)[:3]}")

    if text.count("{") != text.count("}"):
        return fail("unbalanced braces in project.pbxproj")

    swift_on_disk = []
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "Lumen")):
        for name in files:
            if name.endswith(".swift"):
                swift_on_disk.append(os.path.join(dirpath, name))

    sources_section = re.search(r"Begin PBXSourcesBuildPhase section(.*?)End PBXSourcesBuildPhase", text, re.S)
    if not sources_section:
        return fail("missing PBXSourcesBuildPhase")
    listed = len(re.findall(r"^\t\t\t\t[0-9A-F]{24},", sources_section.group(1), re.MULTILINE))
    if listed != len(swift_on_disk):
        return fail(f"project lists {listed} sources, disk has {len(swift_on_disk)}")

    resources_section = re.search(r"Begin PBXResourcesBuildPhase section(.*?)End PBXResourcesBuildPhase", text, re.S)
    if not resources_section or not re.search(
        r"^\t\t\t\t[0-9A-F]{24},", resources_section.group(1), re.MULTILINE
    ):
        return fail("asset catalog missing from Resources phase")
    if not os.path.exists(os.path.join(ROOT, "Lumen", "Resources", "Assets.xcassets", "Contents.json")):
        return fail("Assets.xcassets/Contents.json is missing")

    scheme = open(SCHEME, encoding="utf-8").read()
    target_id = re.search(r"BlueprintIdentifier = \"([0-9A-F]{24})\"", scheme)
    if not target_id or target_id.group(1) not in defined:
        return fail("scheme does not reference a defined target")
    if "LumenApp" not in scheme:
        return fail("scheme is not named LumenApp")

    print(f"OK: {len(defined)} objects, {listed} sources, resources + scheme valid")
    return 0


if __name__ == "__main__":
    sys.exit(main())
