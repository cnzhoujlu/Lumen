#!/usr/bin/env python3
"""Sanity-check the generated Xcode project without Xcode.

Verifies that every 24-hex identifier referenced in project.pbxproj is defined,
that both targets list every Swift file on disk (app + UI tests), that the
resource phase contains the asset catalog, and that the shared scheme points at
real targets and wires up the test action. Exits non-zero with a readable
message on the first problem.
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


def swift_files(directory: str) -> list[str]:
    base = os.path.join(ROOT, directory)
    found: list[str] = []
    for dirpath, _dirs, files in os.walk(base):
        for name in files:
            if name.endswith(".swift"):
                found.append(os.path.join(dirpath, name))
    return found


def main() -> int:
    text = open(PROJECT, encoding="utf-8").read()
    defined = set(DEF_RE.findall(text))
    referenced = set(ID_RE.findall(text)) - defined
    if referenced:
        return fail(f"{len(referenced)} dangling object ids, e.g. {sorted(referenced)[:3]}")

    if text.count("{") != text.count("}"):
        return fail("unbalanced braces in project.pbxproj")

    app_sources = swift_files("Lumen")
    test_sources = swift_files("LumenUITests")
    widget_sources = swift_files("LumenWidgets")
    shared_sources = swift_files("Lumen/Shared")

    sources_section = re.search(r"Begin PBXSourcesBuildPhase section(.*?)End PBXSourcesBuildPhase", text, re.S)
    if not sources_section:
        return fail("missing PBXSourcesBuildPhase")
    listed = len(re.findall(r"^\t\t\t\t[0-9A-F]{24},", sources_section.group(1), re.MULTILINE))
    # Shared files compile into both the app and the widget extension.
    expected = len(app_sources) + len(test_sources) + len(widget_sources) + len(shared_sources)
    if listed != expected:
        return fail(f"project lists {listed} sources, disk has {expected}")

    if "com.apple.product-type.bundle.ui-testing" not in text:
        return fail("UI test target missing (no ui-testing product type)")
    if "TEST_TARGET_NAME = LumenApp;" not in text:
        return fail("UI test target is not wired to LumenApp")
    if "PBXTargetDependency" not in text:
        return fail("UI test target has no dependency on the app")

    if widget_sources:
        if "com.apple.product-type.app-extension" not in text:
            return fail("widget extension target missing")
        if "PRODUCT_BUNDLE_IDENTIFIER = com.cnzhou.lumen.widget;" not in text:
            return fail("widget bundle id is wrong")
        if "PBXCopyFilesBuildPhase" not in text or "Embed Foundation Extensions" not in text:
            return fail("widget extension is not embedded in the app")

    resources_section = re.search(r"Begin PBXResourcesBuildPhase section(.*?)End PBXResourcesBuildPhase", text, re.S)
    if not resources_section or not re.search(
        r"^\t\t\t\t[0-9A-F]{24},", resources_section.group(1), re.MULTILINE
    ):
        return fail("asset catalog missing from Resources phase")
    if not os.path.exists(os.path.join(ROOT, "Lumen", "Resources", "Assets.xcassets", "Contents.json")):
        return fail("Assets.xcassets/Contents.json is missing")

    scheme = open(SCHEME, encoding="utf-8").read()
    blueprints = re.findall(r"BlueprintIdentifier = \"([0-9A-F]{24})\"", scheme)
    if not blueprints:
        return fail("scheme does not reference any target")
    missing = [b for b in blueprints if b not in defined]
    if missing:
        return fail(f"scheme references undefined target ids {missing[:2]}")
    if "LumenApp" not in scheme:
        return fail("scheme is not named LumenApp")
    if "<TestableReference" not in scheme:
        return fail("scheme TestAction has no TestableReference")

    print(f"OK: {len(defined)} objects, {listed} sources ({len(app_sources)} app + {len(test_sources)} UI tests)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
