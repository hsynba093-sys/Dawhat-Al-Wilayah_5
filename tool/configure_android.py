#!/usr/bin/env python3
"""
Configures and strictly verifies Android project files during CI builds:
- Sets Arabic app label ("دوحة الولاية")
- Adds required permissions (internet, wake-lock, foreground-service mediaPlayback,
  location, vibration, notifications, boot, exact alarm)
- Adds flutter_local_notifications scheduled + boot receivers (checked independently)
- Adds audio_service AudioService (foregroundServiceType=mediaPlayback) and
  MediaButtonReceiver (checked independently)
- Updates MainActivity(.kt/.java) to import & extend AudioServiceActivity
  (or AudioServiceFragmentActivity)
- Creates monochrome notification icon res/drawable/ic_stat_recitation.xml
- Creates res/raw/keep.xml so R8 shrinkResources keeps notification/action icons
- Enables core library desugaring (desugar_jdk_libs:2.1.4) and multiDex
- Strictly verifies every requirement and exits non-zero if anything is missing

Uses Python standard library only.
"""

from __future__ import annotations

import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ANDROID_NS = "http://schemas.android.com/apk/res/android"
TOOLS_NS = "http://schemas.android.com/tools"
A_NAME = f"{{{ANDROID_NS}}}name"
A_EXPORTED = f"{{{ANDROID_NS}}}exported"
A_FGS_TYPE = f"{{{ANDROID_NS}}}foregroundServiceType"
T_KEEP = f"{{{TOOLS_NS}}}keep"

PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.WAKE_LOCK",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.VIBRATE",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.SCHEDULE_EXACT_ALARM",
]

REQUIRED_KEEP_TOKENS = (
    "@drawable/*",
    "@mipmap/ic_launcher",
)

SCHEDULED_RECEIVER_NAME = (
    "com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"
)
BOOT_RECEIVER_NAME = (
    "com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver"
)
AUDIO_SERVICE_NAME = "com.ryanheise.audioservice.AudioService"
MEDIA_BUTTON_RECEIVER_NAME = "com.ryanheise.audioservice.MediaButtonReceiver"

SCHEDULED_RECEIVER_SNIPPET = f"""
        <receiver
            android:exported="false"
            android:name="{SCHEDULED_RECEIVER_NAME}" />
"""

BOOT_RECEIVER_SNIPPET = f"""
        <receiver
            android:exported="false"
            android:name="{BOOT_RECEIVER_NAME}">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON" />
            </intent-filter>
        </receiver>
"""

AUDIO_SERVICE_SNIPPET = f"""
        <service
            android:name="{AUDIO_SERVICE_NAME}"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true"
            tools:ignore="Instantiatable">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService" />
            </intent-filter>
        </service>
"""

MEDIA_BUTTON_RECEIVER_SNIPPET = f"""
        <receiver
            android:name="{MEDIA_BUTTON_RECEIVER_NAME}"
            android:exported="true"
            tools:ignore="Instantiatable">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON" />
            </intent-filter>
        </receiver>
"""

# Minimal 24x24 monochrome white icon (open book / crescent motif) for status bar & media notification.
STAT_ICON_XML = """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M18,2H6C4.9,2 4,2.9 4,4v16c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2V4C20,2.9 19.1,2 18,2zM18,20H6V4h5v7l2.5,-1.5L16,11V4h2V20z" />
</vector>
"""

KEEP_XML = """<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools"
    tools:keep="@drawable/*,@mipmap/ic_launcher" />
"""


def _strip_comments(code: str) -> str:
    without_block = re.sub(r"/\*.*?\*/", "", code, flags=re.S)
    return re.sub(r"//[^\n]*", "", without_block)


def _insert_before_app_close(text: str, snippet: str) -> str:
    updated, count = re.subn(
        r"([ \t]*)</application>",
        lambda m: snippet + m.group(1) + "</application>",
        text,
        count=1,
    )
    if count == 0:
        raise RuntimeError("Could not find </application> tag in AndroidManifest.xml")
    return updated


def configure_manifest(manifest_path: Path) -> None:
    if not manifest_path.is_file():
        raise FileNotFoundError(f"AndroidManifest.xml not found at {manifest_path}")

    text = manifest_path.read_text(encoding="utf-8")

    # 1. Arabic app label
    text = re.sub(
        r'android:label="[^"]*"',
        'android:label="دوحة الولاية"',
        text,
        count=1,
    )

    # 1b. Ensure xmlns:tools is declared on <manifest> for tools:ignore
    if "xmlns:tools=" not in text:
        text = re.sub(
            r"(<manifest\b[^>]*?)(>)",
            r'\1\n    xmlns:tools="http://schemas.android.com/tools"\2',
            text,
            count=1,
        )

    # 2. Missing permissions before <application>
    missing_perms = [
        f'    <uses-permission android:name="{p}" />'
        for p in PERMISSIONS
        if f'android:name="{p}"' not in text
    ]
    if missing_perms:
        block = "\n".join(missing_perms) + "\n\n"
        updated, count = re.subn(
            r"([ \t]*)<application\b",
            lambda m: block + m.group(1) + "<application",
            text,
            count=1,
        )
        if count == 0:
            raise RuntimeError("Could not find <application> tag in AndroidManifest.xml")
        text = updated

    # 3. Notification receivers checked independently
    if SCHEDULED_RECEIVER_NAME not in text:
        text = _insert_before_app_close(text, SCHEDULED_RECEIVER_SNIPPET)
    if BOOT_RECEIVER_NAME not in text:
        text = _insert_before_app_close(text, BOOT_RECEIVER_SNIPPET)

    # 4. AudioService + MediaButtonReceiver checked independently (Android 13/14/15+)
    if AUDIO_SERVICE_NAME not in text:
        text = _insert_before_app_close(text, AUDIO_SERVICE_SNIPPET)
    if MEDIA_BUTTON_RECEIVER_NAME not in text:
        text = _insert_before_app_close(text, MEDIA_BUTTON_RECEIVER_SNIPPET)

    manifest_path.write_text(text, encoding="utf-8")
    print(f"Updated {manifest_path}")


def configure_notification_resources(app_dir: Path) -> None:
    res_dir = app_dir / "src" / "main" / "res"
    drawable_dir = res_dir / "drawable"
    raw_dir = res_dir / "raw"
    drawable_dir.mkdir(parents=True, exist_ok=True)
    raw_dir.mkdir(parents=True, exist_ok=True)

    icon_path = drawable_dir / "ic_stat_recitation.xml"
    if not icon_path.is_file() or icon_path.read_text(encoding="utf-8") != STAT_ICON_XML:
        icon_path.write_text(STAT_ICON_XML, encoding="utf-8")
        print(f"Wrote {icon_path}")

    keep_path = raw_dir / "keep.xml"
    if not keep_path.is_file():
        keep_path.write_text(KEEP_XML, encoding="utf-8")
        print(f"Wrote {keep_path}")
        return

    # Merge required tokens into existing keep.xml without overwriting user rules.
    existing = keep_path.read_text(encoding="utf-8")
    try:
        root = ET.fromstring(existing)
    except ET.ParseError as exc:
        raise RuntimeError(f"Invalid XML in {keep_path}: {exc}") from exc

    current_keep = root.attrib.get(T_KEEP, "")
    tokens = [t.strip() for t in current_keep.split(",") if t.strip()]
    changed = False
    for token in REQUIRED_KEEP_TOKENS:
        if token not in tokens:
            tokens.append(token)
            changed = True

    if changed:
        merged_value = ",".join(tokens)
        if 'tools:keep="' in existing:
            updated = re.sub(
                r'tools:keep="[^"]*"',
                f'tools:keep="{merged_value}"',
                existing,
                count=1,
            )
        else:
            if "xmlns:tools=" not in existing:
                existing = re.sub(
                    r"(<resources\b[^>]*?)(/?>)",
                    rf'\1 xmlns:tools="{TOOLS_NS}"\2',
                    existing,
                    count=1,
                )
            updated = re.sub(
                r"(<resources\b[^>]*?)(/?>)",
                rf'\1 tools:keep="{merged_value}"\2',
                existing,
                count=1,
            )
        keep_path.write_text(updated, encoding="utf-8")
        print(f"Merged required icons into {keep_path}")
    else:
        print(f"Keep rules already configured at {keep_path}")


def _inject_in_block(text: str, block_name: str, snippet: str, marker: str) -> str:
    if marker in text:
        return text
    pattern = re.compile(rf"(\b{re.escape(block_name)}\s*\{{)")
    if pattern.search(text):
        return pattern.sub(rf"\1\n{snippet}", text, count=1)
    return text


def configure_gradle(app_dir: Path) -> None:
    kts_path = app_dir / "build.gradle.kts"
    groovy_path = app_dir / "build.gradle"

    if kts_path.is_file():
        text = kts_path.read_text(encoding="utf-8")
        text = _inject_in_block(
            text,
            "defaultConfig",
            "        multiDexEnabled = true",
            "multiDexEnabled",
        )
        text = _inject_in_block(
            text,
            "compileOptions",
            "        isCoreLibraryDesugaringEnabled = true",
            "isCoreLibraryDesugaringEnabled",
        )
        if "desugar_jdk_libs" not in text:
            dep_line = '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")'
            if re.search(r"\bdependencies\s*\{", text):
                text = re.sub(
                    r"(\bdependencies\s*\{)",
                    rf"\1\n{dep_line}",
                    text,
                    count=1,
                )
            else:
                text = text.rstrip() + f"\n\ndependencies {{\n{dep_line}\n}}\n"
        kts_path.write_text(text, encoding="utf-8")
        print(f"Updated {kts_path} (Kotlin DSL desugaring enabled)")
        return

    if groovy_path.is_file():
        text = groovy_path.read_text(encoding="utf-8")
        text = _inject_in_block(
            text,
            "defaultConfig",
            "        multiDexEnabled true",
            "multiDexEnabled",
        )
        text = _inject_in_block(
            text,
            "compileOptions",
            "        coreLibraryDesugaringEnabled true",
            "coreLibraryDesugaringEnabled",
        )
        if "desugar_jdk_libs" not in text:
            dep_line = "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'"
            if re.search(r"\bdependencies\s*\{", text):
                text = re.sub(
                    r"(\bdependencies\s*\{)",
                    rf"\1\n{dep_line}",
                    text,
                    count=1,
                )
            else:
                text = text.rstrip() + f"\n\ndependencies {{\n{dep_line}\n}}\n"
        groovy_path.write_text(text, encoding="utf-8")
        print(f"Updated {groovy_path} (Groovy desugaring enabled)")
        return

    raise FileNotFoundError(f"No build.gradle(.kts) found in {app_dir}")


def _find_main_activities(app_dir: Path) -> list[Path]:
    src_main = app_dir / "src" / "main"
    return sorted(
        list(src_main.glob("kotlin/**/MainActivity.kt"))
        + list(src_main.glob("java/**/MainActivity.java"))
    )


def _ensure_import(text: str, import_fqn: str, is_java: bool) -> str:
    if re.search(rf"^\s*import\s+{re.escape(import_fqn)}\s*;?\s*$", text, flags=re.M):
        return text
    import_line = f"import {import_fqn};" if is_java else f"import {import_fqn}"
    package_match = re.search(r"^\s*package\s+[^\n]+\n", text, flags=re.M)
    if package_match:
        end = package_match.end()
        return text[:end] + f"\n{import_line}\n" + text[end:]
    return f"{import_line}\n" + text


def configure_main_activity(app_dir: Path) -> None:
    candidates = _find_main_activities(app_dir)
    if not candidates:
        raise FileNotFoundError(
            f"No MainActivity(.kt/.java) found under {app_dir / 'src' / 'main'}"
        )

    kt_super_re = re.compile(
        r"\b(class\s+MainActivity\s*:\s*)(FlutterFragmentActivity|FlutterActivity|AudioServiceFragmentActivity|AudioServiceActivity)\s*\("
    )
    java_super_re = re.compile(
        r"\b(class\s+MainActivity\s+extends\s+)(FlutterFragmentActivity|FlutterActivity|AudioServiceFragmentActivity|AudioServiceActivity)\b"
    )

    for path in candidates:
        text = path.read_text(encoding="utf-8")
        is_java = path.suffix == ".java"
        super_re = java_super_re if is_java else kt_super_re
        clean_code = _strip_comments(text)
        match = super_re.search(clean_code)
        if not match:
            raise RuntimeError(
                f"MainActivity at {path} does not extend FlutterActivity/"
                "FlutterFragmentActivity/AudioServiceActivity."
            )

        current_super = match.group(2)
        if current_super in ("AudioServiceActivity", "AudioServiceFragmentActivity"):
            target_class = current_super
        elif current_super == "FlutterFragmentActivity":
            target_class = "AudioServiceFragmentActivity"
        else:
            target_class = "AudioServiceActivity"

        target_fqn = f"com.ryanheise.audioservice.{target_class}"
        updated = text
        if current_super != target_class:
            updated = updated.replace(
                f"io.flutter.embedding.android.{current_super}",
                target_fqn,
            )
            updated = super_re.sub(rf"\1{target_class}" + ("" if is_java else "("), updated, count=1)

        updated = _ensure_import(updated, target_fqn, is_java=is_java)

        if updated != text:
            path.write_text(updated, encoding="utf-8")
            print(f"Updated {path} to extend {target_class}")
        else:
            print(f"MainActivity already configured at {path}")


def _element_has_action(elem: ET.Element, action_name: str) -> bool:
    for intent_filter in elem.findall("intent-filter"):
        for action in intent_filter.findall("action"):
            if action.attrib.get(A_NAME) == action_name:
                return True
    return False


def verify_android_config(root: Path) -> list[str]:
    errors: list[str] = []
    app_dir = root / "android" / "app"
    manifest_path = app_dir / "src" / "main" / "AndroidManifest.xml"

    # 1. Manifest verification via XML parser
    if not manifest_path.is_file():
        errors.append(f"Missing AndroidManifest.xml at {manifest_path}")
    else:
        raw_manifest = manifest_path.read_text(encoding="utf-8")
        if "xmlns:tools=" not in raw_manifest:
            errors.append("AndroidManifest.xml missing xmlns:tools declaration.")
        try:
            manifest_root = ET.fromstring(raw_manifest)
        except ET.ParseError as exc:
            errors.append(f"Malformed XML in AndroidManifest.xml: {exc}")
            manifest_root = None

        if manifest_root is not None:
            declared_perms = {
                el.attrib.get(A_NAME)
                for el in manifest_root.findall("uses-permission")
            }
            for perm in PERMISSIONS:
                if perm not in declared_perms:
                    errors.append(f"AndroidManifest.xml missing permission: {perm}")

            app_el = manifest_root.find("application")
            if app_el is None:
                errors.append("AndroidManifest.xml missing <application> element.")
            else:
                services = {
                    el.attrib.get(A_NAME): el for el in app_el.findall("service")
                }
                audio_svc = services.get(AUDIO_SERVICE_NAME)
                if audio_svc is None:
                    errors.append(
                        f"AndroidManifest.xml missing <service> {AUDIO_SERVICE_NAME}"
                    )
                else:
                    if audio_svc.attrib.get(A_FGS_TYPE) != "mediaPlayback":
                        errors.append(
                            f"{AUDIO_SERVICE_NAME} must declare "
                            'android:foregroundServiceType="mediaPlayback"'
                        )
                    if audio_svc.attrib.get(A_EXPORTED) != "true":
                        errors.append(
                            f'{AUDIO_SERVICE_NAME} must declare android:exported="true"'
                        )
                    if not _element_has_action(
                        audio_svc, "android.media.browse.MediaBrowserService"
                    ):
                        errors.append(
                            f"{AUDIO_SERVICE_NAME} missing MediaBrowserService intent-filter"
                        )

                receivers = {
                    el.attrib.get(A_NAME): el for el in app_el.findall("receiver")
                }
                media_btn = receivers.get(MEDIA_BUTTON_RECEIVER_NAME)
                if media_btn is None:
                    errors.append(
                        f"AndroidManifest.xml missing <receiver> {MEDIA_BUTTON_RECEIVER_NAME}"
                    )
                else:
                    if media_btn.attrib.get(A_EXPORTED) != "true":
                        errors.append(
                            f'{MEDIA_BUTTON_RECEIVER_NAME} must declare android:exported="true"'
                        )
                    if not _element_has_action(
                        media_btn, "android.intent.action.MEDIA_BUTTON"
                    ):
                        errors.append(
                            f"{MEDIA_BUTTON_RECEIVER_NAME} missing MEDIA_BUTTON intent-filter"
                        )

                if SCHEDULED_RECEIVER_NAME not in receivers:
                    errors.append(
                        f"AndroidManifest.xml missing <receiver> {SCHEDULED_RECEIVER_NAME}"
                    )
                if BOOT_RECEIVER_NAME not in receivers:
                    errors.append(
                        f"AndroidManifest.xml missing <receiver> {BOOT_RECEIVER_NAME}"
                    )

    # 2. MainActivity verification
    activities = _find_main_activities(app_dir)
    if not activities:
        errors.append(
            f"No MainActivity(.kt/.java) found under {app_dir / 'src' / 'main'}"
        )
    else:
        for path in activities:
            clean = _strip_comments(path.read_text(encoding="utf-8"))
            is_java = path.suffix == ".java"
            if is_java:
                super_match = re.search(
                    r"\bclass\s+MainActivity\s+extends\s+(AudioServiceFragmentActivity|AudioServiceActivity)\b",
                    clean,
                )
            else:
                super_match = re.search(
                    r"\bclass\s+MainActivity\s*:\s*(AudioServiceFragmentActivity|AudioServiceActivity)\s*\(",
                    clean,
                )
            if not super_match:
                errors.append(
                    f"{path} does not extend AudioServiceActivity or AudioServiceFragmentActivity."
                )
                continue
            target_cls = super_match.group(1)
            fqn = f"com.ryanheise.audioservice.{target_cls}"
            if not re.search(rf"^\s*import\s+{re.escape(fqn)}\s*;?\s*$", clean, flags=re.M):
                errors.append(f"{path} is missing import {fqn}.")

    # 3. Notification small icon verification
    icon_path = app_dir / "src" / "main" / "res" / "drawable" / "ic_stat_recitation.xml"
    if not icon_path.is_file():
        errors.append(f"Missing notification icon at {icon_path}")
    else:
        try:
            icon_root = ET.fromstring(icon_path.read_text(encoding="utf-8"))
            if icon_root.tag != "vector":
                errors.append(f"{icon_path} must have <vector> root element.")
        except ET.ParseError as exc:
            errors.append(f"Malformed XML in {icon_path}: {exc}")

    # 4. Resource shrinking keep.xml verification
    keep_path = app_dir / "src" / "main" / "res" / "raw" / "keep.xml"
    if not keep_path.is_file():
        errors.append(f"Missing resource keep file at {keep_path}")
    else:
        try:
            keep_root = ET.fromstring(keep_path.read_text(encoding="utf-8"))
            keep_tokens = {
                t.strip()
                for t in keep_root.attrib.get(T_KEEP, "").split(",")
                if t.strip()
            }
            for req in REQUIRED_KEEP_TOKENS:
                if req not in keep_tokens:
                    errors.append(f"{keep_path} tools:keep is missing {req}")
        except ET.ParseError as exc:
            errors.append(f"Malformed XML in {keep_path}: {exc}")

    # 5. build.gradle(.kts) verification
    kts_path = app_dir / "build.gradle.kts"
    groovy_path = app_dir / "build.gradle"
    gradle_path = kts_path if kts_path.is_file() else groovy_path
    if not gradle_path.is_file():
        errors.append(f"Missing build.gradle(.kts) in {app_dir}")
    else:
        gradle_text = gradle_path.read_text(encoding="utf-8")
        if "desugar_jdk_libs" not in gradle_text:
            errors.append(f"{gradle_path} missing desugar_jdk_libs dependency.")
        if "multiDexEnabled" not in gradle_text:
            errors.append(f"{gradle_path} missing multiDexEnabled.")

    return errors


def main() -> int:
    args = sys.argv[1:]
    verify_only = False
    if "--verify-only" in args:
        verify_only = True
        args = [a for a in args if a != "--verify-only"]

    root = Path(args[0]) if args else Path(".")
    app_dir = root / "android" / "app"

    if not verify_only:
        try:
            configure_manifest(app_dir / "src" / "main" / "AndroidManifest.xml")
            configure_main_activity(app_dir)
            configure_notification_resources(app_dir)
            configure_gradle(app_dir)
        except Exception as exc:
            print(f"ERROR configuring Android project: {exc}", file=sys.stderr)
            return 1

    errors = verify_android_config(root)
    if errors:
        print("ERROR: Android media notification verification failed:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        "Verified Android configuration: AudioService (mediaPlayback), "
        "MediaButtonReceiver, MainActivity (AudioServiceActivity), "
        "ic_stat_recitation.xml, keep.xml, permissions, and desugaring."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
