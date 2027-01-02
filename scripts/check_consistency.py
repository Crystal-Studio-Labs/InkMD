#!/usr/bin/env python3
"""InkMD repository consistency validator (stdlib-only).

Checks:
  1. Version parity across Flutter, Web, Linux install.sh, and Windows Inno Setup.
  2. Optional release tag parity (--expected-tag vX.Y.Z).
  3. Android dual-flavor manifest invariants (play vs direct).
  4. Linux .desktop entry and MIME XML validity.
  5. Absence of stale root flutter_app/ directory or tracked artifacts.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Optional

ROOT = Path(__file__).resolve().parent.parent


@dataclass
class CheckResult:
    name: str
    status: str  # "pass" | "warn" | "fail"
    message: str


def read_text(rel_path: str) -> Optional[str]:
    p = ROOT / rel_path
    if not p.is_file():
        return None
    return p.read_text(encoding="utf-8")


def extract(pattern: str, text: Optional[str], flags: int = 0) -> Optional[str]:
    if text is None:
        return None
    m = re.search(pattern, text, flags)
    return m.group(1) if m else None


def check_stale_flutter_app() -> CheckResult:
    stale_dir = ROOT / "flutter_app"
    disk_exists = stale_dir.exists()
    tracked_out = ""
    if shutil.which("git"):
        res = subprocess.run(
            ["git", "ls-files", "flutter_app"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        tracked_out = res.stdout.strip()

    if disk_exists or tracked_out:
        details = []
        if disk_exists:
            details.append("directory exists on disk")
        if tracked_out:
            count = len(tracked_out.splitlines())
            details.append(f"{count} tracked file(s) in git")
        return CheckResult(
            "stale_flutter_app",
            "fail",
            f"Stale root flutter_app/ detected ({'; '.join(details)}).",
        )
    return CheckResult("stale_flutter_app", "pass", "No stale root flutter_app/ present.")


def check_version_parity(expected_tag: Optional[str]) -> list[CheckResult]:
    results: list[CheckResult] = []

    pubspec = read_text("apps/flutter/pubspec.yaml")
    app_info = read_text("apps/flutter/lib/core/app_info.dart")
    web_changelog = read_text("apps/web/src/core/changelog.ts")
    web_pkg = read_text("apps/web/package.json")
    install_sh = read_text("apps/flutter/linux/packaging/install.sh")
    iss = read_text("apps/flutter/windows/packaging/inkmd_installer.iss")

    pubspec_ver_full = extract(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:\+[0-9]+)?)\s*$", pubspec, re.M)
    pubspec_ver = None
    pubspec_build = None
    if pubspec_ver_full:
        if "+" in pubspec_ver_full:
            pubspec_ver, build_str = pubspec_ver_full.split("+", 1)
            pubspec_build = int(build_str)
        else:
            pubspec_ver = pubspec_ver_full

    web_pkg_ver = None
    if web_pkg:
        try:
            web_pkg_ver = json.loads(web_pkg).get("version")
        except json.JSONDecodeError as exc:
            results.append(CheckResult("web_package_json", "fail", f"Invalid JSON in apps/web/package.json: {exc}"))

    versions: dict[str, Optional[str]] = {
        "apps/flutter/pubspec.yaml": pubspec_ver,
        "apps/flutter/lib/core/app_info.dart": extract(r"static const String version\s*=\s*'([^']+)';", app_info),
        "apps/web/src/core/changelog.ts": extract(r"export const INKMD_VERSION\s*=\s*'([^']+)';", web_changelog),
        "apps/web/package.json": web_pkg_ver,
        "apps/flutter/linux/packaging/install.sh": extract(r'^VERSION="([^"]+)"', install_sh, re.M),
        "apps/flutter/windows/packaging/inkmd_installer.iss": extract(r'#define\s+MyAppVersion\s+"([^"]+)"', iss),
    }

    missing = [path for path, ver in versions.items() if not ver]
    if missing:
        results.append(
            CheckResult("version_extraction", "fail", f"Could not extract version from: {', '.join(missing)}")
        )
        return results

    unique = set(versions.values())
    if len(unique) != 1:
        summary = ", ".join(f"{Path(k).name}={v}" for k, v in versions.items())
        results.append(CheckResult("version_parity", "fail", f"Version mismatch detected: {summary}"))
    else:
        canonical = next(iter(unique))
        results.append(CheckResult("version_parity", "pass", f"All 6 version sources match: {canonical}"))

    # Check Flutter buildNumber parity
    app_info_build_str = extract(r"static const int buildNumber\s*=\s*([0-9]+);", app_info)
    if pubspec_build is not None and app_info_build_str is not None:
        app_info_build = int(app_info_build_str)
        if pubspec_build != app_info_build:
            results.append(
                CheckResult(
                    "build_number_parity",
                    "fail",
                    f"Build number mismatch: pubspec.yaml={pubspec_build}, app_info.dart={app_info_build}",
                )
            )
        else:
            results.append(
                CheckResult("build_number_parity", "pass", f"Flutter build number matches: {pubspec_build}")
            )
    else:
        results.append(
            CheckResult(
                "build_number_parity",
                "warn",
                "Could not compare buildNumber between pubspec.yaml and app_info.dart.",
            )
        )

    # Check top changelog entry matches INKMD_VERSION
    top_changelog_ver = extract(r"version:\s*'([^']+)'", web_changelog)
    if top_changelog_ver and versions["apps/web/src/core/changelog.ts"]:
        if top_changelog_ver != versions["apps/web/src/core/changelog.ts"]:
            results.append(
                CheckResult(
                    "web_changelog_top_entry",
                    "fail",
                    f"Top CHANGELOG_ENTRIES version ({top_changelog_ver}) != INKMD_VERSION ({versions['apps/web/src/core/changelog.ts']})",
                )
            )
        else:
            results.append(
                CheckResult("web_changelog_top_entry", "pass", f"Top Web changelog entry matches: {top_changelog_ver}")
            )

    if expected_tag:
        normalized = expected_tag.lstrip("v")
        if pubspec_ver != normalized:
            results.append(
                CheckResult(
                    "release_tag_parity",
                    "fail",
                    f"Expected release tag '{expected_tag}' ({normalized}) != pubspec version ({pubspec_ver}).",
                )
            )
        else:
            results.append(
                CheckResult("release_tag_parity", "pass", f"Release tag '{expected_tag}' matches pubspec version.")
            )

    return results


def check_android_manifests(strict_flavors: bool) -> list[CheckResult]:
    results: list[CheckResult] = []
    main_path = "apps/flutter/android/app/src/main/AndroidManifest.xml"
    play_path = "apps/flutter/android/app/src/play/AndroidManifest.xml"
    direct_path = "apps/flutter/android/app/src/direct/AndroidManifest.xml"

    main_xml = read_text(main_path)
    if main_xml is None:
        results.append(CheckResult("android_main_manifest", "fail", f"Missing {main_path}"))
        return results

    if "REQUEST_INSTALL_PACKAGES" in main_xml:
        results.append(
            CheckResult(
                "android_main_no_install_packages",
                "fail",
                f"{main_path} MUST NOT contain REQUEST_INSTALL_PACKAGES.",
            )
        )
    else:
        results.append(
            CheckResult(
                "android_main_no_install_packages",
                "pass",
                f"{main_path} has no REQUEST_INSTALL_PACKAGES permission.",
            )
        )

    if "FileProvider" in main_xml:
        results.append(
            CheckResult(
                "android_main_no_file_provider",
                "fail" if strict_flavors else "warn",
                f"{main_path} still declares FileProvider (should live only in src/direct/).",
            )
        )
    else:
        results.append(
            CheckResult(
                "android_main_no_file_provider",
                "pass",
                f"{main_path} does not expose FileProvider.",
            )
        )

    play_dir = ROOT / "apps/flutter/android/app/src/play"
    play_xml = read_text(play_path)
    if play_xml is not None:
        if "REQUEST_INSTALL_PACKAGES" in play_xml:
            results.append(
                CheckResult(
                    "android_play_manifest",
                    "fail",
                    f"{play_path} MUST NOT contain REQUEST_INSTALL_PACKAGES.",
                )
            )
        else:
            results.append(
                CheckResult(
                    "android_play_manifest",
                    "pass",
                    f"{play_path} omits REQUEST_INSTALL_PACKAGES.",
                )
            )
    elif play_dir.exists():
        results.append(
            CheckResult(
                "android_play_manifest",
                "pass",
                "src/play/ exists without overriding manifest (inherits clean main manifest).",
            )
        )
    else:
        results.append(
            CheckResult(
                "android_play_manifest",
                "fail" if strict_flavors else "warn",
                "Android 'play' flavor directory (src/play/) not created yet.",
            )
        )

    direct_xml = read_text(direct_path)
    if direct_xml is None:
        results.append(
            CheckResult(
                "android_direct_manifest",
                "fail" if strict_flavors else "warn",
                f"{direct_path} not created yet (dual-flavor updater pending).",
            )
        )
    else:
        has_req = "REQUEST_INSTALL_PACKAGES" in direct_xml
        has_fp = "FileProvider" in direct_xml
        if has_req and has_fp:
            results.append(
                CheckResult(
                    "android_direct_manifest",
                    "pass",
                    f"{direct_path} contains REQUEST_INSTALL_PACKAGES and FileProvider.",
                )
            )
        else:
            missing = []
            if not has_req:
                missing.append("REQUEST_INSTALL_PACKAGES")
            if not has_fp:
                missing.append("FileProvider")
            results.append(
                CheckResult(
                    "android_direct_manifest",
                    "fail",
                    f"{direct_path} missing required declaration(s): {', '.join(missing)}.",
                )
            )

    return results


def check_linux_desktop_and_mime() -> list[CheckResult]:
    results: list[CheckResult] = []
    desktop_rel = "apps/flutter/linux/packaging/com.crystal.studio.labs.inkmd.desktop"
    mime_rel = "apps/flutter/linux/packaging/com.crystal.studio.labs.inkmd.xml"
    desktop_path = ROOT / desktop_rel
    mime_path = ROOT / mime_rel

    if not desktop_path.is_file():
        results.append(CheckResult("linux_desktop_entry", "fail", f"Missing {desktop_rel}"))
    else:
        text = desktop_path.read_text(encoding="utf-8")
        required = ["[Desktop Entry]", "Type=Application", "Name=", "Exec=", "Icon=", "Categories=", "MimeType="]
        missing = [k for k in required if k not in text]
        if missing:
            results.append(
                CheckResult("linux_desktop_entry", "fail", f"{desktop_rel} missing fields: {', '.join(missing)}")
            )
        elif shutil.which("desktop-file-validate"):
            proc = subprocess.run(
                ["desktop-file-validate", str(desktop_path)],
                capture_output=True,
                text=True,
                check=False,
            )
            if proc.returncode != 0:
                msg = (proc.stdout + proc.stderr).strip()
                results.append(CheckResult("linux_desktop_entry", "fail", f"desktop-file-validate failed: {msg}"))
            else:
                results.append(CheckResult("linux_desktop_entry", "pass", f"{desktop_rel} passed desktop-file-validate."))
        else:
            results.append(CheckResult("linux_desktop_entry", "pass", f"{desktop_rel} has all required keys."))

    if not mime_path.is_file():
        results.append(CheckResult("linux_mime_xml", "fail", f"Missing {mime_rel}"))
    else:
        try:
            tree = ET.parse(mime_path)
            root_el = tree.getroot()
            ns = ""
            if root_el.tag.startswith("{"):
                ns = root_el.tag.split("}", 1)[0] + "}"
            mime_types = root_el.findall(f"{ns}mime-type")
            md_type = next((el for el in mime_types if el.attrib.get("type") == "text/markdown"), None)
            if md_type is None:
                results.append(CheckResult("linux_mime_xml", "fail", f"{mime_rel} missing text/markdown mime-type."))
            else:
                globs = {g.attrib.get("pattern") for g in md_type.findall(f"{ns}glob")}
                needed = {"*.md", "*.markdown"}
                if not needed.issubset(globs):
                    results.append(
                        CheckResult(
                            "linux_mime_xml",
                            "fail",
                            f"{mime_rel} missing glob pattern(s): {', '.join(sorted(needed - globs))}",
                        )
                    )
                else:
                    if shutil.which("xmllint"):
                        proc = subprocess.run(
                            ["xmllint", "--noout", str(mime_path)],
                            capture_output=True,
                            text=True,
                            check=False,
                        )
                        if proc.returncode != 0:
                            results.append(
                                CheckResult("linux_mime_xml", "fail", f"xmllint failed: {proc.stderr.strip()}")
                            )
                        else:
                            results.append(
                                CheckResult("linux_mime_xml", "pass", f"{mime_rel} valid XML with text/markdown globs.")
                            )
                    else:
                        results.append(
                            CheckResult("linux_mime_xml", "pass", f"{mime_rel} valid XML with text/markdown globs.")
                        )
        except ET.ParseError as exc:
            results.append(CheckResult("linux_mime_xml", "fail", f"Malformed XML in {mime_rel}: {exc}"))

    return results


def main() -> int:
    parser = argparse.ArgumentParser(description="InkMD repository consistency checks.")
    parser.add_argument("--expected-tag", help="Assert repo version matches release tag (e.g. v1.0.4).")
    parser.add_argument("--strict-flavors", action="store_true", help="Fail if Android play/direct flavor dirs are missing.")
    parser.add_argument("--json", action="store_true", help="Output JSON report to stdout.")
    args = parser.parse_args()

    checks: list[CheckResult] = []
    checks.append(check_stale_flutter_app())
    checks.extend(check_version_parity(args.expected_tag))
    checks.extend(check_android_manifests(args.strict_flavors))
    checks.extend(check_linux_desktop_and_mime())

    passed = sum(1 for c in checks if c.status == "pass")
    warned = sum(1 for c in checks if c.status == "warn")
    failed = sum(1 for c in checks if c.status == "fail")

    if args.json:
        print(
            json.dumps(
                {
                    "tool": "check_consistency.py",
                    "passed": passed,
                    "warned": warned,
                    "failed": failed,
                    "ok": failed == 0,
                    "checks": [asdict(c) for c in checks],
                },
                indent=2,
            )
        )
    else:
        for c in checks:
            tag = {"pass": "PASS", "warn": "WARN", "fail": "FAIL"}[c.status]
            print(f"[{tag}] {c.name}: {c.message}")
        print(f"Summary: {passed} passed, {warned} warning(s), {failed} failed.")

    return 1 if failed > 0 else 0


if __name__ == "__main__":
    sys.exit(main())
