import os, re, subprocess, sys, time, pathlib
APK, OUT, HOW, DOOR, PKG = sys.argv[1], pathlib.Path('res'), sys.argv[2], sys.argv[3], 'app.waqti.thameen'
OUT.mkdir(exist_ok=True)
def run(c, t=60):
    try: r = subprocess.run(c, shell=True, capture_output=True, text=True, timeout=t, errors='replace'); return (r.stdout + r.stderr).strip()
    except subprocess.TimeoutExpired: return 'timeout'
def sh(c, t=40): return run("adb shell '" + c + "'", t)
def say(*a): print(time.strftime('%H:%M:%S'), *a, flush=True)
SDK = os.environ['ANDROID_HOME']; log = open(OUT / 'emulator.txt', 'w')
e = subprocess.Popen([SDK + '/emulator/emulator', '-avd', 'test', '-port', '5554', '-no-window', '-gpu', HOW, '-noaudio', '-no-boot-anim', '-camera-back', 'none', '-no-snapshot', '-memory', '4096', '-verbose'], stdout=log, stderr=log)
run('adb wait-for-device', 300)
for _ in range(90):
    if sh('getprop sys.boot_completed') == '1': break
    time.sleep(3)
time.sleep(25); say('up', sh('getprop ro.build.version.release'), run('adb root')); time.sleep(4); run('adb wait-for-device')
say(sh('getprop | grep -iE "hwui|egl|vulkan|gles"')[:900])
say(run('adb install -r ' + APK, 200)); sh(f'pm grant {PKG} android.permission.POST_NOTIFICATIONS')
shelf = '{&quot;hello&quot;:true,&quot;goal&quot;:20,&quot;taste-asked&quot;:true}'
(OUT / 's.xml').write_text(f"<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n<string name=\"data\">{shelf}</string>\n</map>\n")
run(f'adb push {OUT}/s.xml /data/local/tmp/s.xml'); d = f'/data/data/{PKG}'; p = d + '/shared_prefs'
sh(f'mkdir -p {p}; cp /data/local/tmp/s.xml {p}/shelf-guest.xml; chown -R $(stat -c %u:%g {d}) {p}; chcon -R $(stat -c %C {d}) {p}')
run('adb logcat -c'); say(sh(f'am start -W -n {PKG}/.MainActivity' + ('' if DOOR == 'home' else f' --es open {DOOR}'))[-90:].replace('\n', ' '))
lc = subprocess.Popen('adb logcat -v time > res/logcat.txt', shell=True)
t0 = time.time()
while time.time() - t0 < 110:
    rss = run("ps -eo rss,comm | grep qemu | sort -rn | head -1"); free = run("free -m | awk 'NR==2{print $7}'")
    mem = sh(f'dumpsys meminfo {PKG} | grep -E "Graphics:|GL mtrack|TOTAL PSS|Native Heap:"', 25)
    say(round(time.time() - t0), 's | emulator', rss, '| free MB', free, '| ended', e.poll(), '|', re.sub(r'\s+', ' ', mem)[:260])
    if e.poll() is not None: break
    time.sleep(3)
say(sh(f'dumpsys gfxinfo {PKG} | grep -E "Total frames|Janky|Pipeline|percentile" | head -8')); run('adb shell screencap -p /sdcard/p.png; adb pull /sdcard/p.png res/p.png')
say('THE EMULATOR', 'DIED with ' + str(e.poll()) if e.poll() is not None else 'LIVES'); lc.kill(); log.flush()
print(run('tail -45 res/emulator.txt')); print(run('sudo dmesg | tail -12')); print(run("grep -nE 'FATAL|Fatal|SIG|OutOfMemory|tombstone|E/OpenGL|E/RenderThread|E/vulkan|W/OpenGL' res/logcat.txt | tail -25")); e.kill()
