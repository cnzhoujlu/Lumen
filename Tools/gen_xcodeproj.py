#!/usr/bin/env python3
"""Generate Lumen.xcodeproj/project.pbxproj from the files on disk.

The project file is a build artefact of this script: every Swift file under
`Lumen/` becomes a source build phase entry, every `.xcassets` becomes a
resource. Run it after adding or removing files:

    python Tools/gen_xcodeproj.py

Keeping the generator in the repository means the checked-in `.xcodeproj` can
always be reproduced byte-for-byte, so CI and Xcode agree on the file list.
"""

from __future__ import annotations

import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJECT_NAME = "Lumen"
TARGET_NAME = "LumenApp"
BUNDLE_ID = "com.cnzhou.lumen"
DEPLOYMENT_TARGET = "17.0"
SOURCE_DIR = "Lumen"
TEST_DIR = "LumenUITests"
TEST_TARGET_NAME = "LumenAppUITests"
TEST_BUNDLE_ID = BUNDLE_ID + ".uitests"
WIDGET_DIR = "LumenWidgets"
WIDGET_TARGET_NAME = "LumenWidgetsExtension"
WIDGET_BUNDLE_ID = BUNDLE_ID + ".widget"
# Compiled into both the app and the widget extension.
SHARED_FILES = ["Lumen/Shared/CountdownActivity.swift"]

# Stable 24-hex identifiers derived from a seed string (Xcode only needs them
# to be unique and uppercase; stability keeps diffs small).
def oid(seed: str) -> str:
    return hashlib.md5(seed.encode("utf-8")).hexdigest()[:24].upper()


def swift_files(directory: str = SOURCE_DIR) -> list[str]:
    found: list[str] = []
    base = os.path.join(ROOT, directory)
    if not os.path.isdir(base):
        return found
    for dirpath, _dirnames, filenames in os.walk(base):
        for name in filenames:
            if name.endswith(".swift"):
                rel = os.path.relpath(os.path.join(dirpath, name), ROOT)
                found.append(rel.replace("\\", "/"))
    return sorted(found)


def asset_catalogs() -> list[str]:
    base = os.path.join(ROOT, SOURCE_DIR)
    found = []
    for dirpath, dirnames, _filenames in os.walk(base):
        for name in list(dirnames):
            if name.endswith(".xcassets"):
                rel = os.path.relpath(os.path.join(dirpath, name), ROOT)
                found.append(rel.replace("\\", "/"))
                dirnames.remove(name)
    return sorted(found)


def group_tree(paths: list[str]) -> dict:
    """Nested dict describing the PBXGroup hierarchy for `paths`."""
    tree: dict = {}
    for path in paths:
        parts = path.split("/")
        cursor = tree
        for part in parts[:-1]:
            cursor = cursor.setdefault(part, {})
    return tree


def build_group(
    name: str,
    path: str,
    children: list[str],
    objects: list[str],
    depth: int,
    gid_seed: str | None = None,
) -> str:
    # Groups with the same folder name (Lumen/Shared vs Lumen/Features/Shared)
    # must still get unique ids, so the full path seeds the id.
    gid = oid(f"group:{gid_seed or path or 'main'}")
    lines = [f"\t\t{gid} /* {name} */ = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = ("]
    for child in children:
        lines.append(f"\t\t\t\t{child},")
    lines.append("\t\t\t);")
    if name:
        lines.append(f"\t\t\tname = {name};")
    if path:
        lines.append(f'\t\t\tpath = "{path}";')
    lines.append("\t\t\tsourceTree = \"<group>\";")
    lines.append("\t\t};")
    objects.append("\n".join(lines))
    return gid


def main() -> int:
    sources = swift_files(SOURCE_DIR)
    test_sources = swift_files(TEST_DIR)
    widget_only = swift_files(WIDGET_DIR)
    widget_sources = sorted(widget_only + [p for p in SHARED_FILES if os.path.exists(os.path.join(ROOT, p))])
    assets = asset_catalogs()
    if not sources:
        print("no Swift files found under", SOURCE_DIR)
        return 1

    objects: list[str] = []
    file_refs: list[str] = []
    build_files: list[str] = []

    # File references + build files for sources.
    sources_children = []
    for path in sources:
        fid = oid("file:" + path)
        bid = oid("build:" + path)
        name = os.path.basename(path)
        objects.append(
            "\n".join(
                [
                    f"\t\t{fid} /* {name} */ = {{",
                    "\t\t\tisa = PBXFileReference;",
                    "\t\t\tlastKnownFileType = sourcecode.swift;",
                    f'\t\t\tpath = "{name}";',
                    '\t\t\tsourceTree = "<group>";',
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{bid} /* {name} in Sources */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {fid} /* {name} */;",
                    "\t\t};",
                ]
            )
        )
        file_refs.append(fid)
        build_files.append(bid)
        sources_children.append((path, fid))

    # File references + build files for the UI test bundle.
    test_children: list[str] = []
    test_build_files: list[str] = []
    for path in test_sources:
        fid = oid("testfile:" + path)
        bid = oid("testbuild:" + path)
        name = os.path.basename(path)
        objects.append(
            "\n".join(
                [
                    f"\t\t{fid} /* {name} */ = {{",
                    "\t\t\tisa = PBXFileReference;",
                    "\t\t\tlastKnownFileType = sourcecode.swift;",
                    f'\t\t\tpath = "{name}";',
                    '\t\t\tsourceTree = "<group>";',
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{bid} /* {name} in Sources */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {fid} /* {name} */;",
                    "\t\t};",
                ]
            )
        )
        test_children.append(fid)
        test_build_files.append(bid)

    # Widget extension sources. Shared files reuse the app target's file
    # reference but get their own build file for the extension target.
    widget_children: list[str] = []
    widget_build_files: list[str] = []
    widget_only_set = set(widget_only)
    for path in widget_sources:
        name = os.path.basename(path)
        fid = oid("file:" + path)
        if path in widget_only_set:
            objects.append(
                "\n".join(
                    [
                        f"\t\t{fid} /* {name} */ = {{",
                        "\t\t\tisa = PBXFileReference;",
                        "\t\t\tlastKnownFileType = sourcecode.swift;",
                        f'\t\t\tpath = "{name}";',
                        '\t\t\tsourceTree = "<group>";',
                        "\t\t};",
                    ]
                )
            )
            widget_children.append(fid)

        bid = oid("widgetbuild:" + path)
        objects.append(
            "\n".join(
                [
                    f"\t\t{bid} /* {name} in Sources */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {fid} /* {name} */;",
                    "\t\t};",
                ]
            )
        )
        widget_build_files.append(bid)

    # Asset catalog references.
    resource_children = []
    assets_build = []
    for path in assets:
        fid = oid("file:" + path)
        bid = oid("build:" + path)
        name = os.path.basename(path)
        objects.append(
            "\n".join(
                [
                    f"\t\t{fid} /* {name} */ = {{",
                    "\t\t\tisa = PBXFileReference;",
                    "\t\t\tlastKnownFileType = folder.assetcatalog;",
                    f'\t\t\tpath = "{name}";',
                    '\t\t\tsourceTree = "<group>";',
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{bid} /* {name} in Resources */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {fid} /* {name} */;",
                    "\t\t};",
                ]
            )
        )
        assets_build.append(bid)
        resource_children.append((path, fid))

    # Localizations: one variant group keeps en/fr/zh-Hant inside their .lproj
    # folders instead of flattening them into the bundle root.
    localization_children = []
    lproj_root = os.path.join(ROOT, SOURCE_DIR, "Resources")
    lproj_files = []
    if os.path.isdir(lproj_root):
        for name in sorted(os.listdir(lproj_root)):
            if name.endswith(".lproj"):
                strings_path = os.path.join(lproj_root, name, "Localizable.strings")
                if os.path.exists(strings_path):
                    language = name[: -len(".lproj")]
                    lproj_files.append(
                        (language, f"{SOURCE_DIR}/Resources/{name}/Localizable.strings")
                    )

    if lproj_files:
        variant_id = oid("variant:Localizable.strings")
        for language, path in lproj_files:
            fid = oid("file:" + path)
            objects.append(
                "\n".join(
                    [
                        f"\t\t{fid} /* {language} */ = {{",
                        "\t\t\tisa = PBXFileReference;",
                        "\t\t\tlastKnownFileType = text.plist.strings;",
                        f"\t\t\tname = {language};",
                        f'\t\t\tpath = "{language}.lproj/Localizable.strings";',
                        '\t\t\tsourceTree = "<group>";',
                        "\t\t};",
                    ]
                )
            )
            localization_children.append(fid)

        objects.append(
            "\n".join(
                [
                    f"\t\t{variant_id} /* Localizable.strings */ = {{",
                    "\t\t\tisa = PBXVariantGroup;",
                    "\t\t\tchildren = (",
                    *[f"\t\t\t\t{child}," for child in localization_children],
                    "\t\t\t);",
                    "\t\t\tname = Localizable.strings;",
                    '\t\t\tsourceTree = "<group>";',
                    "\t\t};",
                ]
            )
        )
        localization_build = oid("build:Localizable.strings")
        objects.append(
            "\n".join(
                [
                    f"\t\t{localization_build} /* Localizable.strings in Resources */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {variant_id} /* Localizable.strings */;",
                    "\t\t};",
                ]
            )
        )
        assets_build.append(localization_build)
        resource_children.append((f"{SOURCE_DIR}/Resources/Localizable.strings", variant_id))

    # Bundled dictionary database.
    dictionary_path = f"{SOURCE_DIR}/Resources/ECDICT.csv"
    if os.path.exists(os.path.join(ROOT, dictionary_path)):
        fid = oid("file:" + dictionary_path)
        bid = oid("build:" + dictionary_path)
        objects.append(
            "\n".join(
                [
                    f"\t\t{fid} /* ECDICT.csv */ = {{",
                    "\t\t\tisa = PBXFileReference;",
                    "\t\t\tlastKnownFileType = file;",
                    '\t\t\tpath = "ECDICT.csv";',
                    '\t\t\tsourceTree = "<group>";',
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{bid} /* ECDICT.csv in Resources */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {fid} /* ECDICT.csv */;",
                    "\t\t};",
                ]
            )
        )
        assets_build.append(bid)
        resource_children.append((dictionary_path, fid))

    # Bundled AI Skills. The files keep their original Markdown content, with
    # names that are unique when copied into the app bundle root.
    skills_dir = os.path.join(ROOT, SOURCE_DIR, "Resources", "Skills")
    if os.path.isdir(skills_dir):
        for name in sorted(os.listdir(skills_dir)):
            if not name.endswith(".md"):
                continue
            path = f"{SOURCE_DIR}/Resources/Skills/{name}"
            fid = oid("file:" + path)
            bid = oid("build:" + path)
            objects.append(
                "\n".join(
                    [
                        f"\t\t{fid} /* {name} */ = {{",
                        "\t\t\tisa = PBXFileReference;",
                        "\t\t\tlastKnownFileType = net.daringfireball.markdown;",
                        f'\t\t\tpath = "{name}";',
                        '\t\t\tsourceTree = "<group>";',
                        "\t\t};",
                    ]
                )
            )
            objects.append(
                "\n".join(
                    [
                        f"\t\t{bid} /* {name} in Resources */ = {{",
                        "\t\t\tisa = PBXBuildFile;",
                        f"\t\t\tfileRef = {fid} /* {name} */;",
                        "\t\t};",
                    ]
                )
            )
            assets_build.append(bid)
            resource_children.append((path, fid))

    # Bundled travel reference tables and their licence/attribution notes.
    # Kept as data resources so the datasets can grow without rebuilding the
    # UI around a hard-coded table.
    travel_dir = os.path.join(ROOT, SOURCE_DIR, "Resources", "Travel")
    if os.path.isdir(travel_dir):
        for name in sorted(os.listdir(travel_dir)):
            if not name.endswith((".csv", ".txt")):
                continue
            path = f"{SOURCE_DIR}/Resources/Travel/{name}"
            fid = oid("file:" + path)
            bid = oid("build:" + path)
            objects.append(
                "\n".join(
                    [
                        f"\t\t{fid} /* {name} */ = {{",
                        "\t\t\tisa = PBXFileReference;",
                        "\t\t\tlastKnownFileType = text;",
                        f'\t\t\tpath = "{name}";',
                        '\t\t\tsourceTree = "<group>";',
                        "\t\t};",
                    ]
                )
            )
            objects.append(
                "\n".join(
                    [
                        f"\t\t{bid} /* {name} in Resources */ = {{",
                        "\t\t\tisa = PBXBuildFile;",
                        f"\t\t\tfileRef = {fid} /* {name} */;",
                        "\t\t};",
                    ]
                )
            )
            assets_build.append(bid)
            resource_children.append((path, fid))

    # Groups: one group per directory, nested.
    group_ids: dict[str, str] = {}

    def make_groups(prefix: str, entries: list[tuple[str, str]]) -> list[str]:
        """Return child ids for the group whose folder path is `prefix`.

        `prefix` is used for identifiers only; child groups store a path
        relative to their parent (`App`, not `Lumen/App`).
        """
        buckets: dict[str, list[tuple[str, str]]] = {}
        direct: list[str] = []
        for path, fid in entries:
            rel = path[len(prefix):] if prefix else path
            if "/" in rel:
                head = rel.split("/", 1)[0]
                buckets.setdefault(head, []).append((path, fid))
            else:
                direct.append(fid)
        children = list(direct)
        for head, items in sorted(buckets.items()):
            sub_prefix = (prefix + head + "/") if prefix else (head + "/")
            child_ids = make_groups(sub_prefix, items)
            gid = build_group(head, head, child_ids, objects, 0, gid_seed=sub_prefix)
            group_ids[sub_prefix] = gid
            children.append(gid)
        return children

    source_entries = [(p, fid) for p, fid in sources_children]
    source_group_children = make_groups(SOURCE_DIR + "/", source_entries)

    # Keep asset catalogs reachable through the folder that actually holds them,
    # otherwise Xcode looks for Assets.xcassets at the project root.
    asset_groups: list[str] = []
    if resource_children:
        by_dir: dict[str, list[str]] = {}
        for path, fid in resource_children:
            directory = os.path.dirname(path).replace("\\", "/")
            by_dir.setdefault(directory, []).append(fid)
        for directory, fids in sorted(by_dir.items()):
            group_name = os.path.basename(directory) or "Resources"
            gid = oid(f"assets:{directory}")
            lines = [f"\t\t{gid} /* {group_name} */ = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = ("]
            for fid in fids:
                lines.append(f"\t\t\t\t{fid},")
            lines.append("\t\t\t);")
            lines.append(f"\t\t\tpath = \"{directory}\";")
            lines.append('\t\t\tsourceTree = "<group>";')
            lines.append("\t\t};")
            objects.append("\n".join(lines))
            asset_groups.append(gid)

    source_group = build_group("Lumen", SOURCE_DIR, source_group_children, objects, 0)

    test_group_id = None
    if test_children:
        test_group_id = build_group("LumenUITests", TEST_DIR, test_children, objects, 0)

    widget_group_id = None
    if widget_children:
        widget_group_id = build_group("LumenWidgets", WIDGET_DIR, widget_children, objects, 0)

    products_group_id = oid("group:Products")
    main_group_id = oid("group:main")
    product_ref = oid("product:app")
    objects.append(
        "\n".join(
            [
                f"\t\t{product_ref} /* {TARGET_NAME}.app */ = {{",
                "\t\t\tisa = PBXFileReference;",
                "\t\t\texplicitFileType = wrapper.application;",
                "\t\t\tincludeInIndex = 0;",
                f"\t\t\tpath = {TARGET_NAME}.app;",
                '\t\t\tsourceTree = BUILT_PRODUCTS_DIR;',
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{products_group_id} /* Products */ = {{",
                "\t\t\tisa = PBXGroup;",
                "\t\t\tchildren = (",
                f"\t\t\t\t{product_ref} /* {TARGET_NAME}.app */,",
                *(
                    [
                        f"\t\t\t\t{oid('product:tests')} /* {TEST_TARGET_NAME}.xctest */,"
                    ]
                    if test_children
                    else []
                ),
                *(
                    [
                        f"\t\t\t\t{oid('product:widget')} /* {WIDGET_TARGET_NAME}.appex */,"
                    ]
                    if widget_children
                    else []
                ),
                "\t\t\t);",
                "\t\t\tname = Products;",
                '\t\t\tsourceTree = "<group>";',
                "\t\t};",
            ]
        )
    )
    if test_children:
        objects.append(
            "\n".join(
                [
                    f"\t\t{oid('product:tests')} /* {TEST_TARGET_NAME}.xctest */ = {{",
                    "\t\t\tisa = PBXFileReference;",
                    "\t\t\texplicitFileType = wrapper.cfbundle;",
                    "\t\t\tincludeInIndex = 0;",
                    f"\t\t\tpath = {TEST_TARGET_NAME}.xctest;",
                    '\t\t\tsourceTree = BUILT_PRODUCTS_DIR;',
                    "\t\t};",
                ]
            )
        )
    if widget_children:
        objects.append(
            "\n".join(
                [
                    f"\t\t{oid('product:widget')} /* {WIDGET_TARGET_NAME}.appex */ = {{",
                    "\t\t\tisa = PBXFileReference;",
                    "\t\t\texplicitFileType = wrapper.app-extension;",
                    "\t\t\tincludeInIndex = 0;",
                    f"\t\t\tpath = {WIDGET_TARGET_NAME}.appex;",
                    '\t\t\tsourceTree = BUILT_PRODUCTS_DIR;',
                    "\t\t};",
                ]
            )
        )
    main_children = [source_group]
    if test_group_id:
        main_children.append(test_group_id)
    if widget_group_id:
        main_children.append(widget_group_id)
    main_children.extend(asset_groups)
    main_children.append(products_group_id)
    objects.append(
        "\n".join(
            [
                f"\t\t{main_group_id} = {{",
                "\t\t\tisa = PBXGroup;",
                "\t\t\tchildren = (",
                *[f"\t\t\t\t{c}," for c in main_children],
                "\t\t\t);",
                '\t\t\tsourceTree = "<group>";',
                "\t\t};",
            ]
        )
    )

    # Build phases.
    sources_phase = oid("phase:sources")
    resources_phase = oid("phase:resources")
    frameworks_phase = oid("phase:frameworks")
    objects.append(
        "\n".join(
            [
                f"\t\t{sources_phase} /* Sources */ = {{",
                "\t\t\tisa = PBXSourcesBuildPhase;",
                "\t\t\tbuildActionMask = 2147483647;",
                "\t\t\tfiles = (",
                *[f"\t\t\t\t{b}," for b in build_files],
                "\t\t\t);",
                "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{resources_phase} /* Resources */ = {{",
                "\t\t\tisa = PBXResourcesBuildPhase;",
                "\t\t\tbuildActionMask = 2147483647;",
                "\t\t\tfiles = (",
                *[f"\t\t\t\t{b}," for b in assets_build],
                "\t\t\t);",
                "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                "\t\t};",
            ]
        )
    )
    sqlite_fid = oid("file:libsqlite3.tbd")
    sqlite_bid = oid("build:libsqlite3.tbd")
    objects.append(
        "\n".join(
            [
                f"\t\t{sqlite_fid} /* libsqlite3.tbd */ = {{",
                "\t\t\tisa = PBXFileReference;",
                "\t\t\tlastKnownFileType = sourcecode.text-based-dylib-definition;",
                "\t\t\tname = libsqlite3.tbd;",
                "\t\t\tpath = usr/lib/libsqlite3.tbd;",
                '\t\t\tsourceTree = SDKROOT;',
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{sqlite_bid} /* libsqlite3.tbd in Frameworks */ = {{",
                "\t\t\tisa = PBXBuildFile;",
                f"\t\t\tfileRef = {sqlite_fid} /* libsqlite3.tbd */;",
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{frameworks_phase} /* Frameworks */ = {{",
                "\t\t\tisa = PBXFrameworksBuildPhase;",
                "\t\t\tbuildActionMask = 2147483647;",
                "\t\t\tfiles = (",
                f"\t\t\t\t{sqlite_bid},",
                "\t\t\t);",
                "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                "\t\t};",
            ]
        )
    )

    target_id = oid("target:app")
    project_id = oid("project:root")

    widget_target_id = None
    embed_phase_id = None
    widget_dependency_id = None

    if widget_children:
        widget_target_id = oid("target:widget")
        widget_sources_phase = oid("widgetphase:sources")
        widget_frameworks_phase = oid("widgetphase:frameworks")
        widget_resources_phase = oid("widgetphase:resources")
        embed_phase_id = oid("phase:embed")
        widget_proxy_id = oid("proxy:widget")
        widget_dependency_id = oid("dependency:widget")
        embed_build_file = oid("build:embedWidget")

        objects.append(
            "\n".join(
                [
                    f"\t\t{widget_sources_phase} /* Sources */ = {{",
                    "\t\t\tisa = PBXSourcesBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tfiles = (",
                    *[f"\t\t\t\t{b}," for b in widget_build_files],
                    "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{widget_frameworks_phase} /* Frameworks */ = {{",
                    "\t\t\tisa = PBXFrameworksBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tfiles = (",
                    "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{widget_resources_phase} /* Resources */ = {{",
                    "\t\t\tisa = PBXResourcesBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tfiles = (",
                    "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{embed_build_file} /* {WIDGET_TARGET_NAME}.appex in Embed Foundation Extensions */ = {{",
                    "\t\t\tisa = PBXBuildFile;",
                    f"\t\t\tfileRef = {oid('product:widget')} /* {WIDGET_TARGET_NAME}.appex */;",
                    "\t\t\tsettings = {",
                    "\t\t\t\tATTRIBUTES = (",
                    "\t\t\t\t\tCodeSignOnCopy,",
                    "\t\t\t\t\tRemoveHeadersOnCopy,",
                    "\t\t\t\t);",
                    "\t\t\t};",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{embed_phase_id} /* Embed Foundation Extensions */ = {{",
                    "\t\t\tisa = PBXCopyFilesBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tdstPath = \"\";",
                    "\t\t\tdstSubfolderSpec = 13;",
                    "\t\t\tfiles = (",
                    f"\t\t\t\t{embed_build_file} /* {WIDGET_TARGET_NAME}.appex in Embed Foundation Extensions */,",
                    "\t\t\t);",
                    "\t\t\tname = \"Embed Foundation Extensions\";",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )

        objects.append(
            "\n".join(
                [
                    f"\t\t{widget_proxy_id} /* PBXContainerItemProxy */ = {{",
                    "\t\t\tisa = PBXContainerItemProxy;",
                    f"\t\t\tcontainerPortal = {project_id} /* Project object */;",
                    "\t\t\tproxyType = 1;",
                    f"\t\t\tremoteGlobalIDString = {widget_target_id};",
                    f"\t\t\tremoteInfo = {WIDGET_TARGET_NAME};",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{widget_dependency_id} /* PBXTargetDependency */ = {{",
                    "\t\t\tisa = PBXTargetDependency;",
                    f"\t\t\ttarget = {widget_target_id} /* {WIDGET_TARGET_NAME} */;",
                    f"\t\t\ttargetProxy = {widget_proxy_id} /* PBXContainerItemProxy */;",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{widget_target_id} /* {WIDGET_TARGET_NAME} */ = {{",
                    "\t\t\tisa = PBXNativeTarget;",
                    f"\t\t\tbuildConfigurationList = {oid('cfglist:widget')} /* Build configuration list for PBXNativeTarget \"{WIDGET_TARGET_NAME}\" */;",
                    "\t\t\tbuildPhases = (",
                    f"\t\t\t\t{widget_sources_phase} /* Sources */,",
                    f"\t\t\t\t{widget_frameworks_phase} /* Frameworks */,",
                    f"\t\t\t\t{widget_resources_phase} /* Resources */,",
                    "\t\t\t);",
                    "\t\t\tbuildRules = (",
                    "\t\t\t);",
                    "\t\t\tdependencies = (",
                    "\t\t\t);",
                    f"\t\t\tname = {WIDGET_TARGET_NAME};",
                    f"\t\t\tproductName = {WIDGET_TARGET_NAME};",
                    f"\t\t\tproductReference = {oid('product:widget')} /* {WIDGET_TARGET_NAME}.appex */;",
                    "\t\t\tproductType = \"com.apple.product-type.app-extension\";",
                    "\t\t};",
                ]
            )
        )

    app_build_phases = [sources_phase, frameworks_phase, resources_phase]
    if embed_phase_id:
        app_build_phases.append(embed_phase_id)

    objects.append(
        "\n".join(
            [
                f"\t\t{target_id} /* {TARGET_NAME} */ = {{",
                "\t\t\tisa = PBXNativeTarget;",
                f"\t\t\tbuildConfigurationList = {oid('cfglist:target')} /* Build configuration list for PBXNativeTarget \"{TARGET_NAME}\" */;",
                "\t\t\tbuildPhases = (",
                *[f"\t\t\t\t{phase}," for phase in app_build_phases],
                "\t\t\t);",
                "\t\t\tbuildRules = (",
                "\t\t\t);",
                "\t\t\tdependencies = (",
                *(
                    [f"\t\t\t\t{widget_dependency_id} /* PBXTargetDependency */,"]
                    if widget_dependency_id
                    else []
                ),
                "\t\t\t);",
                f"\t\t\tname = {TARGET_NAME};",
                f"\t\t\tproductName = {TARGET_NAME};",
                f"\t\t\tproductReference = {product_ref} /* {TARGET_NAME}.app */;",
                "\t\t\tproductType = \"com.apple.product-type.application\";",
                "\t\t};",
            ]
        )
    )

    # ------------------------------------------------------------------
    # UI test bundle (LumenAppUITests)
    # ------------------------------------------------------------------
    test_target_id = None
    if test_children:
        test_target_id = oid("target:uitests")
        test_sources_phase = oid("testphase:sources")
        test_frameworks_phase = oid("testphase:frameworks")
        test_resources_phase = oid("testphase:resources")

        objects.append(
            "\n".join(
                [
                    f"\t\t{test_sources_phase} /* Sources */ = {{",
                    "\t\t\tisa = PBXSourcesBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tfiles = (",
                    *[f"\t\t\t\t{b}," for b in test_build_files],
                    "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{test_frameworks_phase} /* Frameworks */ = {{",
                    "\t\t\tisa = PBXFrameworksBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tfiles = (",
                    "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{test_resources_phase} /* Resources */ = {{",
                    "\t\t\tisa = PBXResourcesBuildPhase;",
                    "\t\t\tbuildActionMask = 2147483647;",
                    "\t\t\tfiles = (",
                    "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
                    "\t\t};",
                ]
            )
        )

        # The UI test bundle depends on the app so `xcodebuild test` builds and
        # installs the host app before running the tests.
        proxy_id = oid("proxy:app")
        dependency_id = oid("dependency:app")
        objects.append(
            "\n".join(
                [
                    f"\t\t{proxy_id} /* PBXContainerItemProxy */ = {{",
                    "\t\t\tisa = PBXContainerItemProxy;",
                    f"\t\t\tcontainerPortal = {project_id} /* Project object */;",
                    "\t\t\tproxyType = 1;",
                    f"\t\t\tremoteGlobalIDString = {target_id};",
                    f"\t\t\tremoteInfo = {TARGET_NAME};",
                    "\t\t};",
                ]
            )
        )
        objects.append(
            "\n".join(
                [
                    f"\t\t{dependency_id} /* PBXTargetDependency */ = {{",
                    "\t\t\tisa = PBXTargetDependency;",
                    f"\t\t\ttarget = {target_id} /* {TARGET_NAME} */;",
                    f"\t\t\ttargetProxy = {proxy_id} /* PBXContainerItemProxy */;",
                    "\t\t};",
                ]
            )
        )

        objects.append(
            "\n".join(
                [
                    f"\t\t{test_target_id} /* {TEST_TARGET_NAME} */ = {{",
                    "\t\t\tisa = PBXNativeTarget;",
                    f"\t\t\tbuildConfigurationList = {oid('cfglist:uitests')} /* Build configuration list for PBXNativeTarget \"{TEST_TARGET_NAME}\" */;",
                    "\t\t\tbuildPhases = (",
                    f"\t\t\t\t{test_sources_phase} /* Sources */,",
                    f"\t\t\t\t{test_frameworks_phase} /* Frameworks */,",
                    f"\t\t\t\t{test_resources_phase} /* Resources */,",
                    "\t\t\t);",
                    "\t\t\tbuildRules = (",
                    "\t\t\t);",
                    "\t\t\tdependencies = (",
                    f"\t\t\t\t{dependency_id} /* PBXTargetDependency */,",
                    "\t\t\t);",
                    f"\t\t\tname = {TEST_TARGET_NAME};",
                    f"\t\t\tproductName = {TEST_TARGET_NAME};",
                    f"\t\t\tproductReference = {oid('product:tests')} /* {TEST_TARGET_NAME}.xctest */;",
                    "\t\t\tproductType = \"com.apple.product-type.bundle.ui-testing\";",
                    "\t\t};",
                ]
            )
        )

    debug_id = oid("config:project:debug")
    release_id = oid("config:project:release")
    target_debug_id = oid("config:target:debug")
    target_release_id = oid("config:target:release")

    shared_project_settings = [
        "ALWAYS_SEARCH_USER_PATHS = NO;",
        "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;",
        "CLANG_ANALYZER_NONNULL = YES;",
        "CLANG_ENABLE_MODULES = YES;",
        "CLANG_ENABLE_OBJC_ARC = YES;",
        "CLANG_WARN_BOOL_CONVERSION = YES;",
        "CLANG_WARN_DOCUMENTATION_COMMENTS = YES;",
        "CLANG_WARN_EMPTY_BODY = YES;",
        "CLANG_WARN_UNREACHABLE_CODE = YES;",
        "COPY_PHASE_STRIP = NO;",
        "ENABLE_STRICT_OBJC_MSGSEND = YES;",
        "GCC_C_LANGUAGE_STANDARD = gnu17;",
        "GCC_NO_COMMON_BLOCKS = YES;",
        "IPHONEOS_DEPLOYMENT_TARGET = %s;" % DEPLOYMENT_TARGET,
        "SDKROOT = iphoneos;",
        "SWIFT_EMIT_LOC_STRINGS = YES;",
        "SWIFT_VERSION = 5.0;",
    ]

    objects.append(
        "\n".join(
            [
                f"\t\t{debug_id} /* Debug */ = {{",
                "\t\t\tisa = XCBuildConfiguration;",
                "\t\t\tbuildSettings = {",
                *["\t\t\t\t" + line for line in shared_project_settings],
                "\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;",
                "\t\t\t\tENABLE_TESTABILITY = YES;",
                "\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;",
                "\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (",
                '\t\t\t\t\t"DEBUG=1",',
                '\t\t\t\t\t"$(inherited)",',
                "\t\t\t\t);",
                "\t\t\t\tONLY_ACTIVE_ARCH = YES;",
                "\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;",
                "\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-Onone\";",
                "\t\t\t};",
                "\t\t\tname = Debug;",
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{release_id} /* Release */ = {{",
                "\t\t\tisa = XCBuildConfiguration;",
                "\t\t\tbuildSettings = {",
                *["\t\t\t\t" + line for line in shared_project_settings],
                "\t\t\t\tDEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";",
                "\t\t\t\tENABLE_NS_ASSERTIONS = NO;",
                "\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;",
                "\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-O\";",
                "\t\t\t\tVALIDATE_PRODUCT = YES;",
                "\t\t\t};",
                "\t\t\tname = Release;",
                "\t\t};",
            ]
        )
    )

    target_settings = [
        "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;",
        "CODE_SIGN_ENTITLEMENTS = Lumen/Lumen.entitlements;",
        "CODE_SIGN_STYLE = Automatic;",
        # Resolved from the APPLE_TEAM_ID environment variable at build time so
        # the team id never has to be committed. CI passes it explicitly too.
        'DEVELOPMENT_TEAM = "$(APPLE_TEAM_ID)";',
        "CURRENT_PROJECT_VERSION = 1;",
        "ENABLE_PREVIEWS = YES;",
        "GENERATE_INFOPLIST_FILE = NO;",
        "INFOPLIST_FILE = Lumen/Info.plist;",
        "INFOPLIST_KEY_NSSupportsLiveActivities = YES;",
        'INFOPLIST_KEY_CFBundleDisplayName = "Lumen";',
        'INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.productivity";',
        'INFOPLIST_KEY_NSCameraUsageDescription = "拍摄或扫描错题、作业截图，用于本地文字识别。";',
        'INFOPLIST_KEY_NSMicrophoneUsageDescription = "录制语音提醒备注。";',
        'INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription = "把生成的错题试卷 PDF 保存到相册或文件。";',
        'INFOPLIST_KEY_NSPhotoLibraryUsageDescription = "选择照片以识别作业、导入错题图片。";',
        'INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;',
        'INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;',
        'INFOPLIST_KEY_UILaunchScreen_Generation = YES;',
        'INFOPLIST_KEY_UIRequiresFullScreen = NO;',
        'INFOPLIST_KEY_UIStatusBarStyle = UIStatusBarStyleDefault;',
        'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";',
        'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";',
        "IPHONEOS_DEPLOYMENT_TARGET = %s;" % DEPLOYMENT_TARGET,
        "LD_RUNPATH_SEARCH_PATHS = (",
        '\t\t\t\t\t"$(inherited)",',
        '\t\t\t\t\t"@executable_path/Frameworks",',
        "\t\t\t\t);",
        "MARKETING_VERSION = 1.0;",
        "PRODUCT_BUNDLE_IDENTIFIER = %s;" % BUNDLE_ID,
        "PRODUCT_NAME = \"$(TARGET_NAME)\";",
        "SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "SUPPORTS_MACCATALYST = NO;",
        "SWIFT_EMIT_LOC_STRINGS = YES;",
        "SWIFT_VERSION = 5.0;",
        "TARGETED_DEVICE_FAMILY = \"1,2\";",
    ]

    objects.append(
        "\n".join(
            [
                f"\t\t{target_debug_id} /* Debug */ = {{",
                "\t\t\tisa = XCBuildConfiguration;",
                "\t\t\tbuildSettings = {",
                *["\t\t\t\t" + line for line in target_settings],
                "\t\t\t};",
                "\t\t\tname = Debug;",
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{target_release_id} /* Release */ = {{",
                "\t\t\tisa = XCBuildConfiguration;",
                "\t\t\tbuildSettings = {",
                *["\t\t\t\t" + line for line in target_settings],
                "\t\t\t};",
                "\t\t\tname = Release;",
                "\t\t};",
            ]
        )
    )

    if test_target_id:
        test_debug_id = oid("config:uitests:debug")
        test_release_id = oid("config:uitests:release")
        test_settings = [
            "CODE_SIGN_STYLE = Automatic;",
            "CURRENT_PROJECT_VERSION = 1;",
            "GENERATE_INFOPLIST_FILE = YES;",
            "IPHONEOS_DEPLOYMENT_TARGET = %s;" % DEPLOYMENT_TARGET,
            "LD_RUNPATH_SEARCH_PATHS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"@executable_path/Frameworks",',
            '\t\t\t\t\t"@loader_path/Frameworks",',
            "\t\t\t\t);",
            "MARKETING_VERSION = 1.0;",
            "PRODUCT_BUNDLE_IDENTIFIER = %s;" % TEST_BUNDLE_ID,
            "PRODUCT_NAME = \"$(TARGET_NAME)\";",
            "SUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
            "SWIFT_EMIT_LOC_STRINGS = NO;",
            "SWIFT_VERSION = 5.0;",
            "TARGETED_DEVICE_FAMILY = \"1,2\";",
            "TEST_TARGET_NAME = %s;" % TARGET_NAME,
        ]
        for config_id, config_name in ((test_debug_id, "Debug"), (test_release_id, "Release")):
            objects.append(
                "\n".join(
                    [
                        f"\t\t{config_id} /* {config_name} */ = {{",
                        "\t\t\tisa = XCBuildConfiguration;",
                        "\t\t\tbuildSettings = {",
                        *["\t\t\t\t" + line for line in test_settings],
                        "\t\t\t};",
                        f"\t\t\tname = {config_name};",
                        "\t\t};",
                    ]
                )
            )
        objects.append(
            "\n".join(
                [
                    f"\t\t{oid('cfglist:uitests')} /* Build configuration list for PBXNativeTarget \"{TEST_TARGET_NAME}\" */ = {{",
                    "\t\t\tisa = XCConfigurationList;",
                    "\t\t\tbuildConfigurations = (",
                    f"\t\t\t\t{test_debug_id} /* Debug */,",
                    f"\t\t\t\t{test_release_id} /* Release */,",
                    "\t\t\t);",
                    "\t\t\tdefaultConfigurationIsVisible = 0;",
                    "\t\t\tdefaultConfigurationName = Release;",
                    "\t\t};",
                ]
            )
        )

    if widget_target_id:
        widget_debug_id = oid("config:widget:debug")
        widget_release_id = oid("config:widget:release")
        widget_settings = [
            "APPLICATION_EXTENSION_API_ONLY = YES;",
            "CODE_SIGN_ENTITLEMENTS = LumenWidgets/LumenWidgets.entitlements;",
            "CODE_SIGN_STYLE = Automatic;",
            "CURRENT_PROJECT_VERSION = 1;",
            'DEVELOPMENT_TEAM = "$(APPLE_TEAM_ID)";',
            "GENERATE_INFOPLIST_FILE = NO;",
            "INFOPLIST_FILE = LumenWidgets/Info.plist;",
            "IPHONEOS_DEPLOYMENT_TARGET = %s;" % DEPLOYMENT_TARGET,
            "LD_RUNPATH_SEARCH_PATHS = (",
            '\t\t\t\t\t"$(inherited)",',
            '\t\t\t\t\t"@executable_path/Frameworks",',
            '\t\t\t\t\t"@loader_path/Frameworks",',
            "\t\t\t\t);",
            "MARKETING_VERSION = 1.0;",
            "PRODUCT_BUNDLE_IDENTIFIER = %s;" % WIDGET_BUNDLE_ID,
            "PRODUCT_NAME = \"$(TARGET_NAME)\";",
            "SKIP_INSTALL = YES;",
            "SWIFT_EMIT_LOC_STRINGS = NO;",
            "SWIFT_VERSION = 5.0;",
            "TARGETED_DEVICE_FAMILY = \"1,2\";",
        ]
        for config_id, config_name in ((widget_debug_id, "Debug"), (widget_release_id, "Release")):
            objects.append(
                "\n".join(
                    [
                        f"\t\t{config_id} /* {config_name} */ = {{",
                        "\t\t\tisa = XCBuildConfiguration;",
                        "\t\t\tbuildSettings = {",
                        *["\t\t\t\t" + line for line in widget_settings],
                        "\t\t\t};",
                        f"\t\t\tname = {config_name};",
                        "\t\t};",
                    ]
                )
            )
        objects.append(
            "\n".join(
                [
                    f"\t\t{oid('cfglist:widget')} /* Build configuration list for PBXNativeTarget \"{WIDGET_TARGET_NAME}\" */ = {{",
                    "\t\t\tisa = XCConfigurationList;",
                    "\t\t\tbuildConfigurations = (",
                    f"\t\t\t\t{widget_debug_id} /* Debug */,",
                    f"\t\t\t\t{widget_release_id} /* Release */,",
                    "\t\t\t);",
                    "\t\t\tdefaultConfigurationIsVisible = 0;",
                    "\t\t\tdefaultConfigurationName = Release;",
                    "\t\t};",
                ]
            )
        )

    objects.append(
        "\n".join(
            [
                f"\t\t{oid('cfglist:project')} /* Build configuration list for PBXProject \"{PROJECT_NAME}\" */ = {{",
                "\t\t\tisa = XCConfigurationList;",
                "\t\t\tbuildConfigurations = (",
                f"\t\t\t\t{debug_id} /* Debug */,",
                f"\t\t\t\t{release_id} /* Release */,",
                "\t\t\t);",
                "\t\t\tdefaultConfigurationIsVisible = 0;",
                "\t\t\tdefaultConfigurationName = Release;",
                "\t\t};",
            ]
        )
    )
    objects.append(
        "\n".join(
            [
                f"\t\t{oid('cfglist:target')} /* Build configuration list for PBXNativeTarget \"{TARGET_NAME}\" */ = {{",
                "\t\t\tisa = XCConfigurationList;",
                "\t\t\tbuildConfigurations = (",
                f"\t\t\t\t{target_debug_id} /* Debug */,",
                f"\t\t\t\t{target_release_id} /* Release */,",
                "\t\t\t);",
                "\t\t\tdefaultConfigurationIsVisible = 0;",
                "\t\t\tdefaultConfigurationName = Release;",
                "\t\t\t};",
            ]
        )
    )

    objects.append(
        "\n".join(
            [
                f"\t\t{project_id} /* Project object */ = {{",
                "\t\t\tisa = PBXProject;",
                "\t\t\tattributes = {",
                "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
                "\t\t\t\tLastSwiftUpdateCheck = 1600;",
                "\t\t\t\tLastUpgradeCheck = 1600;",
                "\t\t\t\tTargetAttributes = {",
                f"\t\t\t\t\t{target_id} = {{",
                "\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;",
                "\t\t\t\t\t};",
                *(
                    [
                        f"\t\t\t\t\t{test_target_id} = {{",
                        "\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;",
                        f"\t\t\t\t\t\tTestTargetID = {target_id};",
                        "\t\t\t\t\t};",
                    ]
                    if test_target_id
                    else []
                ),
                *(
                    [
                        f"\t\t\t\t\t{widget_target_id} = {{",
                        "\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;",
                        "\t\t\t\t\t};",
                    ]
                    if widget_target_id
                    else []
                ),
                "\t\t\t\t};",
                "\t\t\t};",
                f"\t\t\tbuildConfigurationList = {oid('cfglist:project')} /* Build configuration list for PBXProject \"{PROJECT_NAME}\" */;",
                "\t\t\tcompatibilityVersion = \"Xcode 14.0\";",
                "\t\t\tdevelopmentRegion = en;",
                "\t\t\thasScannedForEncodings = 0;",
                "\t\t\tknownRegions = (",
                "\t\t\t\ten,",
                '\t\t\t\t"zh-Hans",',
                "\t\t\t\tBase,",
                "\t\t\t);",
                f"\t\t\tmainGroup = {main_group_id};",
                f"\t\t\tproductRefGroup = {products_group_id} /* Products */;",
                "\t\t\tprojectDirPath = \"\";",
                "\t\t\tprojectRoot = \"\";",
                "\t\t\ttargets = (",
                f"\t\t\t\t{target_id} /* {TARGET_NAME} */,",
                *(
                    [f"\t\t\t\t{test_target_id} /* {TEST_TARGET_NAME} */,"]
                    if test_target_id
                    else []
                ),
                *(
                    [f"\t\t\t\t{widget_target_id} /* {WIDGET_TARGET_NAME} */,"]
                    if widget_target_id
                    else []
                ),
                "\t\t\t);",
                "\t\t};",
            ]
        )
    )

    pbxproj = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
        "",
        "/* Begin PBXBuildFile section */",
        *[o for o in objects if "isa = PBXBuildFile;" in o],
        "/* End PBXBuildFile section */",
        "",
        "/* Begin PBXContainerItemProxy section */",
        *[o for o in objects if "isa = PBXContainerItemProxy;" in o],
        "/* End PBXContainerItemProxy section */",
        "",
        "/* Begin PBXCopyFilesBuildPhase section */",
        *[o for o in objects if "isa = PBXCopyFilesBuildPhase;" in o],
        "/* End PBXCopyFilesBuildPhase section */",
        "",
        "/* Begin PBXFileReference section */",
        *[o for o in objects if "isa = PBXFileReference;" in o],
        "/* End PBXFileReference section */",
        "",
        "/* Begin PBXFrameworksBuildPhase section */",
        *[o for o in objects if "isa = PBXFrameworksBuildPhase;" in o],
        "/* End PBXFrameworksBuildPhase section */",
        "",
        "/* Begin PBXGroup section */",
        *[o for o in objects if "isa = PBXGroup;" in o],
        "/* End PBXGroup section */",
        "",
        "/* Begin PBXNativeTarget section */",
        *[o for o in objects if "isa = PBXNativeTarget;" in o],
        "/* End PBXNativeTarget section */",
        "",
        "/* Begin PBXProject section */",
        *[o for o in objects if "isa = PBXProject;" in o],
        "/* End PBXProject section */",
        "",
        "/* Begin PBXResourcesBuildPhase section */",
        *[o for o in objects if "isa = PBXResourcesBuildPhase;" in o],
        "/* End PBXResourcesBuildPhase section */",
        "",
        "/* Begin PBXSourcesBuildPhase section */",
        *[o for o in objects if "isa = PBXSourcesBuildPhase;" in o],
        "/* End PBXSourcesBuildPhase section */",
        "",
        "/* Begin PBXVariantGroup section */",
        *[o for o in objects if "isa = PBXVariantGroup;" in o],
        "/* End PBXVariantGroup section */",
        "",
        "/* Begin PBXTargetDependency section */",
        *[o for o in objects if "isa = PBXTargetDependency;" in o],
        "/* End PBXTargetDependency section */",
        "",
        "/* Begin XCBuildConfiguration section */",
        *[o for o in objects if "isa = XCBuildConfiguration;" in o],
        "/* End XCBuildConfiguration section */",
        "",
        "/* Begin XCConfigurationList section */",
        *[o for o in objects if "isa = XCConfigurationList;" in o],
        "/* End XCConfigurationList section */",
        "\t};",
        f"\trootObject = {project_id} /* Project object */;",
        "}",
        "",
    ]  # noqa: E501

    proj_dir = os.path.join(ROOT, f"{PROJECT_NAME}.xcodeproj")
    os.makedirs(os.path.join(proj_dir, "xcshareddata", "xcschemes"), exist_ok=True)
    os.makedirs(os.path.join(proj_dir, "project.xcworkspace"), exist_ok=True)
    with open(
        os.path.join(proj_dir, "project.xcworkspace", "contents.xcworkspacedata"),
        "w",
        encoding="utf-8",
        newline="\n",
    ) as fh:
        fh.write(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<Workspace version = "1.0">\n'
            '   <FileRef location = "self:">\n'
            "   </FileRef>\n"
            "</Workspace>\n"
        )
    with open(os.path.join(proj_dir, "project.pbxproj"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(pbxproj))

    extra_build_entry = ""
    extra_testables = ""
    widget_build_entry = ""
    if test_target_id:
        extra_build_entry = f"""         <BuildActionEntry buildForTesting = "YES" buildForRunning = "NO" buildForProfiling = "NO" buildForArchiving = "NO" buildForAnalyzing = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "{TEST_TARGET_NAME}.xctest"
               BlueprintName = "{TEST_TARGET_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
"""
        extra_testables = f"""         <TestableReference skipped = "NO" parallelizable = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "{TEST_TARGET_NAME}.xctest"
               BlueprintName = "{TEST_TARGET_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </TestableReference>
"""

    if widget_target_id:
        widget_build_entry = f"""         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{widget_target_id}"
               BuildableName = "{WIDGET_TARGET_NAME}.appex"
               BlueprintName = "{WIDGET_TARGET_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
"""

    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{target_id}"
               BuildableName = "{TARGET_NAME}.app"
               BlueprintName = "{TARGET_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
{extra_build_entry}{widget_build_entry}      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
{extra_testables}      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "{TARGET_NAME}.app"
            BlueprintName = "{TARGET_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "{TARGET_NAME}.app"
            BlueprintName = "{TARGET_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    with open(
        os.path.join(proj_dir, "xcshareddata", "xcschemes", f"{TARGET_NAME}.xcscheme"),
        "w",
        encoding="utf-8",
        newline="\n",
    ) as fh:
        fh.write(scheme)

    print(f"wrote {PROJECT_NAME}.xcodeproj with {len(sources)} Swift files, {len(assets)} asset catalogs")
    return 0


if __name__ == "__main__":
    sys.exit(main())
