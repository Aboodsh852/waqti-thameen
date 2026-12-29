"""The last look at the iPhone app before it is sent: signature, shared group, version and pictures of the app and of its widget.
python3 scripts/archive.py <Waqti.app> [signed]   with "signed", also that it is signed for the store and not for trying out."""
import glob, os, plistlib, subprocess, sys

GROUP, NAME = "group.app.waqti.thameen", "app.waqti.thameen"


def rights(path):
    raw = subprocess.run(["codesign", "-d", "--entitlements", "-", "--xml", path], capture_output=True, check=True).stdout
    return plistlib.loads(raw) if raw else {}


def problems(app, widget, signed=False):
    """app and widget: (what the signature allows, Info.plist)"""
    found = []
    if app[0].get("aps-environment") != "production" or "aps-environment" in widget[0]:
        found.append("Only the iPhone app must have production push permission")
    for name, (allowed, info) in (("app", app), ("widget", widget)):
        if allowed.get("com.apple.security.application-groups") != [GROUP]:
            found.append(f"{name}: the shared group is missing from the signature")
        if info.get("WaqtiAppGroup") != GROUP:
            found.append(f"{name}: the shared group is missing from Info.plist")
        if signed and allowed.get("get-task-allow"):
            found.append(f"{name}: signed for trying out, not for the store")
    if (app[1]["CFBundleIdentifier"], widget[1]["CFBundleIdentifier"]) != (NAME, NAME + ".widgets"):
        found.append("wrong bundle identifiers")
    for key in ("CFBundleVersion", "CFBundleShortVersionString"):
        if app[1][key] != widget[1][key]:
            found.append(f"{key} differs between the app and the widget")
    if app[1].get("ITSAppUsesNonExemptEncryption") is not False:
        found.append("the answer about encryption is missing: Apple would hold the version back")
    return found


if __name__ == "__main__":
    app, signed = sys.argv[1], "signed" in sys.argv[2:]
    widget = glob.glob(app + "/PlugIns/*.appex")[0]
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    both = [(rights(p), plistlib.load(open(p + "/Info.plist", "rb"))) for p in (app, widget)]
    bad = problems(*both, signed=signed)
    for wanted in ("rakwa.json", "rakwa/hall.webp", "PrivacyInfo.xcprivacy", "Assets.car"):
        if not glob.glob(f"{app}/**/{wanted}", recursive=True):
            bad.append("missing from the app: " + wanted)
    for line in bad:
        print("::error::" + line)
    size = sum(os.path.getsize(os.path.join(d, f)) for d, _, names in os.walk(app) for f in names)
    print("version", both[0][1]["CFBundleShortVersionString"], "build", both[0][1]["CFBundleVersion"], f"{size / 1e6:.1f} MB", "WRONG" if bad else "whole")
    sys.exit(1 if bad else 0)
