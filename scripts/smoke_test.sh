#!/usr/bin/env bash
# Installs an APK on the running emulator, opens it twice and fails if it
# crashes. Saves pictures in smoke/ and prints small copies in the log.
set -uo pipefail
# Never wait forever on an emulator that has stopped.
adb() { timeout 90 "$(type -P adb)" "$@"; }
apk="$1"
pkg=pk.zahi.zahi_life
mkdir -p smoke
adb install -r "$apk" || exit 1
adb logcat -c
shot() { adb exec-out screencap -p > "smoke/$1.png"; }
alive() { adb shell pidof "$pkg" > /dev/null || { echo "APP NOT RUNNING at $1"; adb logcat -d | grep -E "AndroidRuntime|FATAL|flutter|DEBUG" | tail -60; exit 1; }; }
adb shell am start -W -n "$pkg/.MainActivity"
sleep 25; alive first-open; shot 1_first_open
adb shell am force-stop "$pkg"; sleep 2
adb shell am start -W -n "$pkg/.MainActivity"
sleep 15; alive second-open; shot 2_second_open
timeout 600 python3 "$(dirname "$0")/emulator_walk.py"; walk=$?
if adb get-state > /dev/null 2>&1; then alive walk; shot 9_end; else echo "EMULATOR IS GONE"; sudo dmesg | tail -15; free -m; fi
echo "--- flutter messages"; adb logcat -d -s flutter:* AndroidRuntime:E | tail -40
pip install -q --break-system-packages pillow
python3 - <<'P'
import base64, glob, io
from PIL import Image
for f in sorted(glob.glob('smoke/*.png')):
    im = Image.open(f).convert('RGB').resize((300, 600))
    b = io.BytesIO(); im.save(b, 'JPEG', quality=60)
    d = base64.b64encode(b.getvalue()).decode()
    for i in range(0, len(d), 4000):
        print('SHOT', 'smoke_' + f.split('/')[-1], d[i:i + 4000])
P
[ "$walk" = 0 ] || { echo "WALK FAILED"; exit 1; }
echo "SMOKE TEST PASSED"
