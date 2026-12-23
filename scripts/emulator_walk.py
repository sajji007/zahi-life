"""Uses the installed app on an emulator: finishes the first start, turns on
the daily messages, adds milk and marks it, and checks that Android really
holds the planned notifications. Buttons are found by their spoken labels."""
import html, re, subprocess, sys, time

PKG = 'pk.zahi.zahi_life'


def adb(*a, binary=False):
    try:
        r = subprocess.run(['adb', *a], capture_output=True, timeout=60)
    except subprocess.TimeoutExpired:
        sys.exit(f'EMULATOR NOT ANSWERING: {a}')
    if b'not found' in r.stderr and b'device' in r.stderr:
        sys.exit('EMULATOR STOPPED')
    return r.stdout if binary else r.stdout.decode(errors='ignore')


def nodes():
    for _ in range(4):
        adb('shell', 'uiautomator', 'dump', '/sdcard/w.xml')
        x = adb('shell', 'cat', '/sdcard/w.xml')
        out = []
        for m in re.finditer(r'<node [^>]*>', x):
            n = m.group(0)
            label = ' '.join(html.unescape(v) for v in re.findall(r'(?:text|content-desc|hint)="([^"]*)"', n) if v)
            b = [int(v) for v in re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', n).groups()]
            if label or 'EditText' in n:
                out.append((label, b, 'class="android.widget.EditText"' in n))
        if out:
            return out
        time.sleep(2)
    return []


def find(label, tries=8):
    for _ in range(tries):
        ns = nodes()
        hit = [n for n in ns if n[0].strip() == label] or [n for n in ns if label in n[0]]
        if hit:
            return hit[-1]
        time.sleep(2)
    sys.exit(f'NOT FOUND: {label}\nON SCREEN: ' + ' | '.join(n[0].replace("\n", " / ") for n in nodes()))


def tap(label):
    _, (a, b, c, d), _ = find(label)
    adb('shell', 'input', 'tap', str((a + c) // 2), str((b + d) // 2))
    print('tapped', label, flush=True)
    time.sleep(2.5)


def shot(name):
    open(f'smoke/{name}.png', 'wb').write(adb('exec-out', 'screencap', '-p', binary=True))


def planned():
    return adb('shell', 'dumpsys', 'alarm').count(f'{PKG}/com.dexterous')


tap('Get started')
for _ in range(4):
    tap('Continue')
tap('Start using Zahi Life')
time.sleep(5)
shot('3_home')
before = planned()
tap('Turn on')
tap('Allow')
time.sleep(5)
after = planned()
print('planned alarms before', before, 'after', after)
if after <= before:
    sys.exit('Android holds no daily message')
shot('4_messages_on')
tap('Daily household')
tap('Milk')
tap('Save')
find('Write the name, the daily amount and the price.')
shot('5_form_message')
time.sleep(4)
a, b, c, d = [n for n in nodes() if n[2]][-1][1]  # the price is the last field
adb('shell', 'input', 'tap', str((a + c) // 2), str((b + d) // 2))
time.sleep(2)
adb('shell', 'input', 'text', '200')
time.sleep(1)
tap('Save')
tap('Came: 1 litre')
find('Today: 1 litre')
shot('6_milk')
adb('shell', 'am', 'force-stop', PKG)
adb('shell', 'am', 'start', '-W', '-n', f'{PKG}/.MainActivity')
time.sleep(12)
find('My day')
shot('7_after_restart')
print('WALK PASSED')
