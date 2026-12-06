#!/usr/bin/env python3
"""Add foreground BLE permissions to generated Android Runner."""
from pathlib import Path
import xml.etree.ElementTree as ET
path = Path("android/app/src/main/AndroidManifest.xml")
ns = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", ns)
tree = ET.parse(path)
root = tree.getroot()
name = "{" + ns + "}name"
spec = {
    "BLUETOOTH": {"maxSdkVersion": "30"},
    "BLUETOOTH_ADMIN": {"maxSdkVersion": "30"},
    "BLUETOOTH_SCAN": {"usesPermissionFlags": "neverForLocation"},
    "BLUETOOTH_CONNECT": {},
    "ACCESS_FINE_LOCATION": {"maxSdkVersion": "30"},
    "ACCESS_COARSE_LOCATION": {"maxSdkVersion": "30"},
    "INTERNET": {},
}
for permission, attrs in spec.items():
    value = "android.permission." + permission
    elem = next((e for e in root.findall("uses-permission") if e.get(name) == value), None)
    if elem is None:
        elem = ET.Element("uses-permission", {name: value})
        root.insert(0, elem)
    for k, v in attrs.items():
        elem.set("{" + ns + "}" + k, v)
tree.write(path, encoding="utf-8", xml_declaration=True)
print("Android foreground BLE permissions configured.")
