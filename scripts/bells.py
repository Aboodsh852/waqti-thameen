#!/usr/bin/env python3
"""Do the notices arrive? Asked of a whole Android system that runs at GitHub (.github/workflows/bells.yml), not of a likeness of it.
The app is closed, the phone sleeps its deepest sleep on its battery, and its clock is moved to a minute before the hour.
python3 scripts/bells.py <apk> <folder for the results> first|asleep|table|clock|restart|update"""
import json, os, pathlib, re, subprocess, sys, time

APK, OUT, PART, PKG = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3], 'app.waqti.thameen'
OUT.mkdir(exist_ok=True)
DAILY, OVER, found, SDK = ['حان وِردك', 'أكمل وِردك', 'تتابعك'], ['أتممت جلستك'], [], 0


class Lost(Exception): """the emulated phone itself is gone"""


def adb(*a, t=60):
    """a machine that draws a phone by itself loses its line to it now and then: asked again"""
    for _ in range(5):
        try:
            r = subprocess.run(['adb', *a], capture_output=True, text=True, timeout=t, errors='replace'); said = (r.stdout + r.stderr).strip()
            if not re.search(r"error: (closed|device offline|device unauthorized|no devices)|(adb|error): device '[^']*' not found", said): return said
        except subprocess.TimeoutExpired: said = 'timeout'
        time.sleep(5)
    if said == 'timeout' and 'device' in subprocess.run(['adb', 'get-state'], capture_output=True, text=True, timeout=30).stdout: return said
    raise Lost(said)


def sh(c, t=60): return adb('shell', c, t=t)
def say(*a): print(time.strftime('%H:%M:%S'), *a, flush=True)
def clock(): return int(re.sub(r'\D', '', sh('date +%s')) or 0)
def runs(): return sh(f'pidof {PKG}') or 'closed'
def sleep(): return sh('dumpsys deviceidle get deep')


def notices():
    """what stands in the shade now: number -> title, line, and the second it was posted by the phone's own clock"""
    out = {}
    for part in sh('dumpsys notification --noredact').split('NotificationRecord(')[1:]:
        n = re.search(r' id=(\d+)', part[:300])
        if f'pkg={PKG} ' not in part[:200] or not n or int(n[1]) in out: continue
        g = lambda k: (re.search(k, part) or [0, ''])[1]
        out[int(n[1])] = (g(r'android\.title=[^(\n]*\((.*?)\)\n'), g(r'android\.text=[^(\n]*\((.*?)\)\n'), int(g(r'mUpdateTimeMs=(\d+)') or 0) // 1000)
    return out


def held(title):
    """what the system holds for the app, and how late it allows itself to be"""
    t = sh('dumpsys alarm').splitlines()
    keep = [x for i, l in enumerate(t) if PKG in l and 'Alarm{' in l for x in t[i:i + 5] + ['']]
    with open(OUT / 'alarms.txt', 'a', encoding='utf-8') as f: f.write(f'== {title}\n' + '\n'.join(keep) + '\n')
    w = re.findall(r'tag=\*walarm\*:(\w+).*?window=(\S+)', '\n'.join(keep), re.S)
    say('the system holds', w, '|', title); return w


def picture(name, shade=True):
    if shade: sh('input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; cmd statusbar expand-notifications'); time.sleep(3)
    sh('screencap -p /sdcard/p.png'); adb('pull', '/sdcard/p.png', str(OUT / f'{name}.png'))
    if shade: sh('cmd statusbar collapse')


def expect(case, number, words, due, most):
    """waits for the notice. One that was posted before its hour is another one. How late it came is counted by the phone's own clock"""
    row = dict(part=PART, android=SDK, case=case, sleep=sleep(), app=runs(), arrived=False); end = time.time() + most
    while time.time() < end and not row['arrived']:
        n = notices().get(number)
        if n and n[2] >= due - 3 and any(w in n[0] for w in words): row.update(arrived=True, late=n[2] - due, title=n[0], line=n[1])
        else: time.sleep(1.5)
    if not row['arrived']: row.update(there=str(notices()), holds=str(held('missing: ' + case)))
    if row['arrived']: time.sleep(14); row['once'] = notices().get(number, n)[2] == n[2]  # and it is not said again
    found.append(row); say('ARRIVED' if row['arrived'] else 'MISSING', row); picture(f'{len(found)}-notice')


def screen():
    for _ in range(3):
        sh('rm -f /sdcard/u.xml; uiautomator dump /sdcard/u.xml', t=40); x = sh('cat /sdcard/u.xml')
        if '<node' in x: return x
    return x


def tap(what, scroll=False, tries=6, at=''):
    """a word on the screen, or the name of a button of the system. [at] is its place when the page moves without end and cannot be read"""
    for _ in range(tries):
        x = screen()
        for n in re.findall(r'<node [^>]*?>', x):
            if f'text="{what}"' in n or f'content-desc="{what}"' in n or f':id/{what}"' in n:
                a, b, c, d = map(int, re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', n).groups())
                if scroll and b > 2100: break  # under the bar at the foot
                sh(f'input tap {(a + c) // 2} {(b + d) // 2}'); return True
        if scroll: sh('input swipe 540 1700 540 900 400')
        time.sleep(1.5)
    if at: say('touched at its place:', what); sh('input tap ' + at); return True
    (OUT / 'seen.xml').write_text(x, encoding='utf-8'); picture('not-found', False); say('not on the screen:', what); return False


def seed(name, rows):
    """what the reader chose, written where the app keeps it"""
    f = OUT / 'seed.xml'; f.write_text("<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n" + '\n'.join(rows) + '\n</map>\n', encoding='utf-8')
    adb('push', str(f), '/data/local/tmp/seed.xml'); f.unlink(); d = f'/data/data/{PKG}'; p = d + '/shared_prefs'
    sh(f'mkdir -p {p}; cp /data/local/tmp/seed.xml {p}/{name}.xml; chown -R $(stat -c %u:%g {d}) {p}; chmod 771 {p}; chmod 660 {p}/{name}.xml; chcon -R $(stat -c %C {d}) {p}')


def session(minutes): seed('focus', ['<string name="owner">guest</string>', f'<int name="target" value="{minutes}" />'])


def ready(leave=True, remind=True, minutes=25):
    say(adb('install', '-r', APK, t=240))
    if leave and SDK >= 33: say('leave given', sh(f'pm grant {PKG} android.permission.POST_NOTIFICATIONS'))
    sh('settings put global auto_time 0; settings put global auto_time_zone 0; settings put system screen_off_timeout 600000; settings put global hide_error_dialogs 1; cmd alarm set-timezone Etc/GMT-3')
    for _ in range(20):  # a phone just born is busy with itself
        load = sh('cat /proc/loadavg').split(' ')[0]
        if re.match(r'[0-3]\.', load): break
        time.sleep(6)
    say('clock', sh("date '+%F %T %z'"), 'load', load)
    shelf = json.dumps({'hello': True, 'goal': 20, 'ladder': True, 'taste-asked': True, 'last': 'sh-12028', 'recent': 'sh-12028', 'pos-sh-12028': 40, 'total-sh-12028': 560}).replace('"', '&quot;')
    seed('shelf-guest', [f'<string name="data">{shelf}</string>'])
    if remind: seed('bell', ['<int name="at" value="1200" />'])
    session(minutes)


def start(door=''): say(sh(f"am start -W -n {PKG}/.MainActivity {'--es open ' + door if door else ''}")[-60:].replace('\n', ' ')); time.sleep(12)
def wake(): sh('dumpsys deviceidle unforce; dumpsys battery reset; input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard'); time.sleep(2)


def close():
    """home, and the system closes the app as it does when it needs the memory"""
    sh('input keyevent KEYCODE_HOME'); time.sleep(3)
    for _ in range(5):
        sh(f'am kill {PKG}'); time.sleep(1.5)
        if runs() == 'closed': return


def away():
    """home, the app closed by the system, the screen dark, no charger, the deepest sleep"""
    close(); sh('input keyevent KEYCODE_SLEEP; dumpsys battery unplug; dumpsys deviceidle enable all'); time.sleep(2)
    say(sh('dumpsys deviceidle force-idle deep')[-60:], '|', sleep(), '| the app:', runs())


def eight():
    """the next eight in the evening where the phone is: the hour that the app has set. To move the clock over it would only ring it at once.
    A phone that starts again may wake in another time zone, so it is asked"""
    now, z = clock(), sh('date +%z')[-5:]; ahead = (int(z[1:3]) * 3600 + int(z[3:]) * 60) * (-1 if z[0] == '-' else 1)
    due = (now + ahead) // 86400 * 86400 + 20 * 3600 - ahead
    return due if due > now + 5 else due + 86400


def evening():
    """a minute before eight. The system wakes the app to say that its clock was set; the app is closed again"""
    due = eight(); said = sh(f'cmd alarm set-time {(due - 60) * 1000}')
    if abs(clock() - due + 60) > 5: said += sh(f'date @{due - 60}; am broadcast -a android.intent.action.TIME_SET')
    time.sleep(7); held('a minute before'); sh(f'am kill {PKG}'); say('clock', sh("date '+%F %T %z'"), said, '| the app:', runs()); return due


def begin():
    if not tap('ابدأ'): raise RuntimeError('the clock did not start')
    return clock()


def first():
    """a new reader: he chooses the reminder himself, and the system asks him"""
    ready(leave=False, remind=False); start(); picture('a-home', False)
    tap('حسابي', tries=3, at='120 2250'); time.sleep(3); tap('ذكّرني بوِردي', scroll=True, tries=9); time.sleep(3); picture('b-asked', False)
    if SDK >= 33: say('the system asked:', tap('permission_allow_button'))
    time.sleep(3); picture('c-hour', False); tap('اعتمد'); time.sleep(3); picture('d-set', False); held('the reader chose eight')
    away(); expect('a new reader allows the notices and chooses eight', 1, DAILY, evening(), 300)


def asleep():
    ready(); start(); picture('a-home', False); held('a day ahead'); away()
    sh(f'am set-standby-bucket {PKG} rare'); say('bucket', sh(f'am get-standby-bucket {PKG}'))
    expect('the app was not opened for days, exact alarms not allowed', 1, DAILY, evening(), 420)
    if SDK < 31: return
    wake(); sh(f'appops set {PKG} SCHEDULE_EXACT_ALARM allow'); start(); held('exact, a day ahead'); away()
    expect('exact alarms allowed', 1, DAILY, evening(), 240)


def table():
    """the phone lies on a table with a dark screen, not yet in its deepest sleep, and its alarm was set a day ahead: the case in which the system may choose its moment.
    The app must not hear that the clock was moved, or it would set its alarm again with a minute left. Then the same with the battery saver"""
    ready(); start(); held('a day ahead'); close(); sh('input keyevent KEYCODE_SLEEP; dumpsys battery unplug'); due = eight()
    say(sh(f'pm disable {PKG}/.BellReceiver')); time.sleep(3); sh(f'cmd alarm set-time {(due - 30) * 1000}'); time.sleep(12)
    say(sh(f'pm enable {PKG}/.BellReceiver'), sh("date '+%F %T %z'"), runs()); held('half a minute before')
    expect('set a day ahead, on a table, exact alarms not allowed', 1, DAILY, due, 780 if SDK >= 31 else 120)
    if SDK < 31: return
    wake(); start(); sh('dumpsys battery unplug; cmd power set-mode 1'); say('battery saver', sh('settings get global low_power')); away(); expect('the battery saver', 1, DAILY, evening(), 420)


def end():
    """the end of a session: the system asks for leave at the first start, the app is closed, then it is allowed exact alarms, then the reader stays before it"""
    ready(leave=SDK < 33, minutes=2); start('focus'); picture('a-clock', False); begun = begin()
    if SDK >= 33: say('the system asked:', tap('permission_allow_button', tries=3))
    time.sleep(2); say('while it runs', notices()); held('a session'); picture('b-running'); away()
    expect('the end of a session, the app closed, exact alarms not allowed', 3, OVER, begun + 120, 300)
    if SDK >= 31:
        wake(); sh(f'am force-stop {PKG}; appops set {PKG} SCHEDULE_EXACT_ALARM allow'); session(1); start('focus'); begun = begin(); time.sleep(2); held('a session, exact'); away()
        expect('the end of a session, the app closed, exact alarms allowed', 3, OVER, begun + 60, 240)
    wake(); sh(f'am force-stop {PKG}'); session(1); start('focus'); begun = begin()
    expect('the end of a session before the reader', 3, OVER, begun + 60, 150); picture('c-over', False)


def restart():
    """the phone is switched off in the middle of a session, and nobody opens the app after that"""
    ready(minutes=6); start('focus'); begun = begin(); time.sleep(3); say('while it runs', notices()); sh('input keyevent KEYCODE_HOME'); time.sleep(3)
    say('restart'); adb('reboot'); time.sleep(20); adb('wait-for-device', t=300)
    for _ in range(100):
        if sh('getprop sys.boot_completed') == '1': break
        time.sleep(3)
    time.sleep(40); adb('root'); time.sleep(4); adb('wait-for-device'); say('up again', clock() - begun, 'seconds after the start of the session'); held('after the restart')
    say('while it runs', notices()); away(); expect('a session that a restart fell into', 3, OVER, begun + 360, 600); told = time.time()
    if SDK < 31: time.sleep(max(0, 570 - time.time() + told))  # an old sleeping phone lets an app ring once in nine minutes, and here a day is shorter than that
    away(); expect('a reminder after a restart, the app not opened since', 1, DAILY, evening(), 300)


def update():
    ready(); start(); sh('input keyevent KEYCODE_HOME'); time.sleep(3); sh(f'am kill {PKG}'); say('updated', adb('install', '-r', APK, t=240)); time.sleep(8)
    held('after the update'); away(); expect('a reminder after an update, the app not opened since', 1, DAILY, evening(), 300)


def phone(again):
    """the first phone comes from the workflow. One that is gone is born again, drawn in another way"""
    global SDK
    if again:
        subprocess.run('free -m; pgrep -a qemu | cut -c1-200; sudo dmesg | tail -15; pkill -9 -f qemu-system; sleep 4', shell=True, timeout=60)
        log = open(OUT / 'emulator.txt', 'a'); how = ['swangle_indirect', 'guest', 'swiftshader_indirect'][again - 1]; say('born again', how)
        subprocess.Popen([os.environ['ANDROID_HOME'] + '/emulator/emulator', '-avd', 'test', '-port', '5554', '-no-window', '-gpu', how, '-noaudio', '-no-boot-anim', '-camera-back', 'none', '-no-snapshot', '-wipe-data', '-memory', '4096'],
                         stdout=log, stderr=log, start_new_session=True)
        subprocess.run(['adb', 'wait-for-device'], timeout=300)
        for _ in range(100):
            if subprocess.run(['adb', 'shell', 'getprop sys.boot_completed'], capture_output=True, text=True, timeout=60).stdout.strip() == '1': break
            time.sleep(4)
        time.sleep(20)
    adb('wait-for-device', t=300); adb('root'); time.sleep(4); adb('wait-for-device')
    SDK = int(sh('getprop ro.build.version.sdk') or 0); say('Android', sh('getprop ro.build.version.release'), 'level', SDK)


for again in range(4):
    found.clear()
    try:
        phone(again); dict(first=first, asleep=asleep, table=table, clock=end, restart=restart, update=update)[PART](); break
    except (Lost, subprocess.TimeoutExpired) as e: say('THE PHONE IS GONE', repr(e)); found.append(dict(part=PART, android=SDK, case='the phone was lost', arrived=False))
    except Exception as e: say(repr(e)); found.append(dict(part=PART, android=SDK, case='the test itself', arrived=False, there=repr(e))); break
try: (OUT / 'crash.txt').write_text(adb('logcat', '-d', '-b', 'crash')[-6000:], encoding='utf-8')
except Lost: pass
(OUT / 'result.json').write_text(json.dumps(found, ensure_ascii=False, indent=1), encoding='utf-8')
sys.exit(0 if found and all(f['arrived'] for f in found) else 1)
