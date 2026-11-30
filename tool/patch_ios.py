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
d["NSMotionUsageDescription"] = "يستخدم التطبيق حساس الحركة لبوصلة القبلة."
d["LSApplicationQueriesSchemes"] = ["https", "http", "tg", "whatsapp"]
p.write_bytes(plistlib.dumps(d))
print("Info.plist patched")

pod = Path("ios/Podfile")
t = pod.read_text(encoding="utf-8")
t = re.sub(r"^#?\s*platform :ios,.*$", "platform :ios, '15.0'", t, count=1, flags=re.M)
if "platform :ios" not in t:
    t = "platform :ios, '15.0'\n" + t
pod.write_text(t, encoding="utf-8")
print("Podfile patched")
