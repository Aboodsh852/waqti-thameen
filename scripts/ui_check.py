"""Click Arabic accessibility labels only on the throwaway CI emulator."""
import os
import re
import subprocess
import time
import xml.etree.ElementTree as ET

if os.getenv("RUNNER_ENVIRONMENT") != "github-hosted" or os.getenv("ANDROID_SERIAL") != "emulator-5554":
    raise SystemExit("Only run inside the CI emulator job")

def adb(*args):
    return subprocess.check_output(["adb", *args], timeout=15)

def find(label, tap=True):
    for _ in range(7):
        time.sleep(1)
        try:
            adb("shell", "uiautomator", "dump", "/data/local/tmp/window.xml")
            tree = ET.fromstring(adb("exec-out", "cat", "/data/local/tmp/window.xml"))
        except (ET.ParseError, subprocess.SubprocessError):
            continue
        for item in tree.iter("node"):
            if item.get("package") != "app.waqti.thameen":
                continue
            if label not in (item.get("text"), item.get("content-desc")):
                continue
            x1,y1,x2,y2 = map(int,re.findall(r"\d+",item.get("bounds")))
            if tap:
                adb("shell","input","tap",str((x1+x2)//2),str((y1+y2)//2))
            print("PASS", label)
            return
    print(adb("logcat","-b","crash","-d","-t","30").decode(errors="replace"))
    raise SystemExit("Not visible: "+label)

find("ظل الزيتون")
find("افتح الكتاب")
find("التالي")
find("٢ / ٥",False)
find("فاصل")
find("إعدادات")
find("إغلاق")
find("عودة")
find("رجوع")
find("التحديات")
find("أوسمة القراءة",False)
find("المكتبة")
find("بحث عالمي",False)
find("حسابي")
find("رقم الهاتف")
find("حساب جديد",False)
