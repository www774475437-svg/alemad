"""Runs on GitHub after `flutter create --platforms ios`: Arabic app name,
background audio, microphone/speech texts, no export-compliance question."""
import plistlib
import re
from pathlib import Path

p = Path("ios/Runner/Info.plist")
d = plistlib.loads(p.read_bytes())
d["CFBundleDisplayName"] = "الشيخ سلمان العماد"
d["CFBundleName"] = "alemad"
d["UIBackgroundModes"] = ["audio", "remote-notification"]
d["ITSAppUsesNonExemptEncryption"] = False
d["NSCameraUsageDescription"] = "يصوّر الشيخ صفحة الكتاب ليراها المستمعون في البث المباشر."
d["NSPhotoLibraryUsageDescription"] = "يختار الشيخ صورة صفحة ليعرضها على المستمعين في البث المباشر."
d["NSMicrophoneUsageDescription"] = "يستخدم التطبيق الميكروفون للبحث الصوتي، وليبثّ الشيخ دروسه مباشرة."
# the live broadcast is handed to the player from inside the phone itself (127.0.0.1)
d["NSAppTransportSecurity"] = {"NSAllowsLocalNetworking": True, "NSAllowsArbitraryLoadsForMedia": True}
d["NSSpeechRecognitionUsageDescription"] = "يستخدم التطبيق التعرف على الكلام للبحث الصوتي."
d["NSLocationWhenInUseUsageDescription"] = "يستخدم التطبيق موقعك لمعرفة اتجاه القبلة."
d["NSLocationAlwaysAndWhenInUseUsageDescription"] = "يستخدم التطبيق موقعك لمعرفة اتجاه القبلة ومواقيت الصلاة، ولا يُرسل إلى أحد."
d["NSLocationAlwaysUsageDescription"] = "يستخدم التطبيق موقعك لمعرفة اتجاه القبلة ومواقيت الصلاة، ولا يُرسل إلى أحد."
d["NSMotionUsageDescription"] = "يستخدم التطبيق حساس الحركة لبوصلة القبلة."
d["LSApplicationQueriesSchemes"] = ["https", "http", "tg", "whatsapp"]
# links that open one answer inside the app: alemad://open/fatwa/<id>
types = [t for t in d.get("CFBundleURLTypes", []) if "alemad" not in t.get("CFBundleURLSchemes", [])]
types.append({"CFBundleTypeRole": "Viewer", "CFBundleURLName": "open", "CFBundleURLSchemes": ["alemad"]})
# Google sign-in comes back to the app through its own address.
IOS_CLIENT = "955256195911-r4bpdkv4ubblrl8hsu06b6jj5sfmhbhg"
d["GIDClientID"] = IOS_CLIENT + ".apps.googleusercontent.com"
types.append({"CFBundleTypeRole": "Editor", "CFBundleURLSchemes": ["com.googleusercontent.apps." + IOS_CLIENT]})
d["CFBundleURLTypes"] = types
d["FlutterDeepLinkingEnabled"] = True
p.write_bytes(plistlib.dumps(d))
print("Info.plist patched")

pod = Path("ios/Podfile")
t = pod.read_text(encoding="utf-8")
t = re.sub(r"^#?\s*platform :ios,.*$", "platform :ios, '15.0'", t, count=1, flags=re.M)
if "platform :ios" not in t:
    t = "platform :ios, '15.0'\n" + t
pod.write_text(t, encoding="utf-8")
print("Podfile patched")

# App Attest (Firebase App Check): lets the AI help know the request comes
# from this very app.
ent = Path("ios/Runner/Runner.entitlements")
ent.write_bytes(plistlib.dumps({"com.apple.developer.devicecheck.appattest-environment": "production",
                                "com.apple.developer.applesignin": ["Default"],
                                "aps-environment": "production"}))
proj = Path("ios/Runner.xcodeproj/project.pbxproj")
t = proj.read_text(encoding="utf-8")
if "CODE_SIGN_ENTITLEMENTS" not in t:
    t = t.replace("INFOPLIST_FILE = Runner/Info.plist;",
                  "INFOPLIST_FILE = Runner/Info.plist;\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;")
    proj.write_text(t, encoding="utf-8")
print("entitlements added:", t.count("CODE_SIGN_ENTITLEMENTS"))
# iPhone only (the store then asks for iPhone pictures only).
t = proj.read_text(encoding="utf-8")
t = re.sub(r'TARGETED_DEVICE_FAMILY = "?[0-9,]+"?;', "TARGETED_DEVICE_FAMILY = 1;", t)
proj.write_text(t, encoding="utf-8")
print("iPhone only")

# The opening: the logo by itself on the page's own colour (light by day, black by night), then the app
# fades in from the very same picture.
import json
import shutil
cat = Path("ios/Runner/Assets.xcassets")
li = cat / "LaunchImage.imageset"
images = []
for mode in ("day", "night"):
    for k in (1, 2, 3):
        name = f"launch_{mode}@{k}x.png"
        shutil.copy(f"tool/launcher/{name}", li / name)
        e = {"idiom": "universal", "filename": name, "scale": f"{k}x"}
        if mode == "night":
            e["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
        images.append(e)
(li / "Contents.json").write_text(json.dumps({"images": images, "info": {"version": 1, "author": "xcode"}}))
col = cat / "LaunchPage.colorset"
col.mkdir(parents=True, exist_ok=True)
rgb = lambda r, g, b: {"color-space": "srgb", "components": {"red": f"{r / 255:.4f}", "green": f"{g / 255:.4f}", "blue": f"{b / 255:.4f}", "alpha": "1.000"}}
(col / "Contents.json").write_text(json.dumps({"colors": [
    {"idiom": "universal", "color": rgb(242, 242, 247)},
    {"idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "dark"}], "color": rgb(0, 0, 0)}],
    "info": {"version": 1, "author": "xcode"}}))
sb = Path("ios/Runner/Base.lproj/LaunchScreen.storyboard")
t = sb.read_text(encoding="utf-8")
t = re.sub(r'<color key="backgroundColor"[^>]*/>', '<color key="backgroundColor" name="LaunchPage"/>', t, count=1)
t = re.sub(r'<image name="LaunchImage"[^>]*/>', '<image name="LaunchImage" width="190" height="190"/>\n        <namedColor name="LaunchPage"><color red="0.949" green="0.949" blue="0.969" alpha="1" colorSpace="custom" customColorSpace="sRGB"/></namedColor>', t, count=1)
sb.write_text(t, encoding="utf-8")
print("launch screen set:", "LaunchPage" in t)
