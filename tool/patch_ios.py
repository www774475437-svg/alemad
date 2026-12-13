"""Runs on GitHub after `flutter create --platforms ios`: Arabic app name,
background audio, microphone/speech texts, no export-compliance question."""
import plistlib
import re
from pathlib import Path

p = Path("ios/Runner/Info.plist")
d = plistlib.loads(p.read_bytes())
d["CFBundleDisplayName"] = "الشيخ سلمان العماد"
d["CFBundleName"] = "alemad"
d["UIBackgroundModes"] = ["audio"]
d["ITSAppUsesNonExemptEncryption"] = False
d["NSMicrophoneUsageDescription"] = "يستخدم التطبيق الميكروفون للبحث الصوتي."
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
                                "com.apple.developer.applesignin": ["Default"]}))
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
