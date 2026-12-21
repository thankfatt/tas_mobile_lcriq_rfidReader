#!/usr/bin/env python3
"""Vá project Flutter (vừa `flutter create`) để tích hợp Zebra RFIDAPI3 SDK.

Chạy ở thư mục gốc project:   python patch_android.py
Script chạy lại nhiều lần vẫn an toàn (idempotent).
"""
import pathlib
import re
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent
OVERLAY = ROOT / "android_overlay"
APP = ROOT / "android" / "app"
AAR_NAME = "rfidapi3ziotcllrplib-2.0.5.297.aar"
MIN_SDK = 30  # theo các app mẫu của Zebra

PERMISSIONS = """    <!-- RFID_PATCHED: quyền cho Zebra RFID SDK + gọi API qua Wi-Fi -->
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
"""
USES_LIBRARY = """        <uses-library android:name="com.qti.qrs.qc_sdk" android:required="false" />
"""


def fail(msg):
    print("LỖI:", msg)
    sys.exit(1)


def patch_gradle():
    kts = APP / "build.gradle.kts"
    groovy = APP / "build.gradle"
    if kts.exists():
        path, is_kts = kts, True
    elif groovy.exists():
        path, is_kts = groovy, False
    else:
        fail("Không thấy android/app/build.gradle(.kts). Chạy script ở thư mục gốc project Flutter.")
    text = path.read_text(encoding="utf-8")

    # minSdk
    new_text, n = re.subn(
        r"(minSdk(?:Version)?)(\s*=\s*|\s+)flutter\.minSdkVersion",
        lambda m: f"{m.group(1)}{m.group(2)}{MIN_SDK}",
        text,
    )
    if n == 0 and not re.search(rf"minSdk(?:Version)?\s*=?\s*{MIN_SDK}\b", text):
        print(f"CẢNH BÁO: không tự sửa được minSdk. Hãy tự đặt minSdk = {MIN_SDK} trong {path.name}")
    text = new_text

    # dependency AAR
    if AAR_NAME not in text:
        if is_kts:
            dep = f'    implementation(files("libs/{AAR_NAME}"))\n'
        else:
            dep = f"    implementation files('libs/{AAR_NAME}')\n"
        m = re.search(r"^dependencies\s*\{\s*\n", text, flags=re.M)
        if m:
            text = text[: m.end()] + dep + text[m.end():]
        else:
            text = text.rstrip("\n") + "\n\ndependencies {\n" + dep + "}\n"
    path.write_text(text, encoding="utf-8")
    print(f"✓ {path.relative_to(ROOT)}: minSdk={MIN_SDK}, thêm AAR Zebra")


def copy_aar():
    libs = APP / "libs"
    libs.mkdir(parents=True, exist_ok=True)
    src = OVERLAY / "libs" / AAR_NAME
    if not src.exists():
        fail(f"Thiếu {src}")
    shutil.copy2(src, libs / AAR_NAME)
    print(f"✓ Đã chép {AAR_NAME} vào android/app/libs/")


def patch_manifest():
    path = APP / "src" / "main" / "AndroidManifest.xml"
    if not path.exists():
        fail("Không thấy AndroidManifest.xml")
    text = path.read_text(encoding="utf-8")
    if "RFID_PATCHED" in text:
        print("• AndroidManifest.xml đã vá trước đó, bỏ qua")
        return
    # quyền: chèn ngay trước <application
    idx = text.find("<application")
    if idx < 0:
        fail("AndroidManifest.xml không có thẻ <application>")
    line_start = text.rfind("\n", 0, idx) + 1
    text = text[:line_start] + PERMISSIONS + text[line_start:]

    # cho phép http (không mã hóa) trong mạng nội bộ + đặt tên app
    def tweak_app(m):
        tag = m.group(0)
        if "usesCleartextTraffic" not in tag:
            tag = tag.replace("<application", '<application\n        android:usesCleartextTraffic="true"', 1)
        tag = re.sub(r'android:label="[^"]*"', 'android:label="RFID Reader"', tag, count=1)
        return tag

    text = re.sub(r"<application[^>]*>", tweak_app, text, count=1, flags=re.S)

    # uses-library (Zebra thiết bị Qualcomm), đặt ngay sau thẻ mở <application ...>
    m = re.search(r"<application[^>]*>\n?", text, flags=re.S)
    text = text[: m.end()] + USES_LIBRARY + text[m.end():]
    path.write_text(text, encoding="utf-8")
    print("✓ AndroidManifest.xml: quyền, cleartext HTTP, uses-library")


def patch_kotlin():
    base = APP / "src" / "main" / "kotlin"
    candidates = list(base.rglob("MainActivity.kt")) if base.exists() else []
    if not candidates:
        java = list((APP / "src" / "main" / "java").rglob("MainActivity.*")) if (APP / "src" / "main" / "java").exists() else []
        fail("Không thấy MainActivity.kt (project cần dùng Kotlin). " + (f"Tìm thấy: {java}" if java else ""))
    main_kt = candidates[0]
    m = re.search(r"^package\s+([\w.]+)", main_kt.read_text(encoding="utf-8"), flags=re.M)
    if not m:
        fail("Không đọc được package của MainActivity.kt")
    pkg = m.group(1)
    for name in ("MainActivity.kt", "RfidManager.kt"):
        src = (OVERLAY / "kotlin" / name).read_text(encoding="utf-8").replace("__PACKAGE__", pkg)
        (main_kt.parent / name).write_text(src, encoding="utf-8")
    print(f"✓ Đã ghi MainActivity.kt + RfidManager.kt (package {pkg})")


def remove_default_test():
    t = ROOT / "test" / "widget_test.dart"
    if t.exists():
        t.unlink()
        print("✓ Đã xóa test/widget_test.dart mặc định (không còn khớp với app)")


if __name__ == "__main__":
    if not (ROOT / "pubspec.yaml").exists():
        fail("Không thấy pubspec.yaml. Đặt script ở thư mục gốc project Flutter.")
    patch_gradle()
    copy_aar()
    patch_manifest()
    patch_kotlin()
    remove_default_test()
    print("\nXong. Tiếp theo: flutter pub get && flutter run")
