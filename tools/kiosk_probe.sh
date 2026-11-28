#!/bin/bash
# Kiosk on vs off on the same emulator: frames drawn while idle and while swiping, focus / inset churn, a screen recording.
APK=$1; OUT=$2; P=$3; PKG=uz.uno.airways
mkdir -p "$OUT"
adb install -r "$APK"
adb shell settings put secure immersive_mode_confirmations confirmed
sleep 30
adb shell am start -n $PKG/.MainActivity; sleep 25
size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1); W=${size%x*}; H=${size#*x}
probe(){ # $1 = label
  adb shell dumpsys gfxinfo $PKG reset >/dev/null; sleep 10
  echo "== $1 idle 10s" >> "$OUT/${P}_probe.txt"; adb shell dumpsys gfxinfo $PKG | grep -E "Total frames|Janky frames:|50th percentile|Slow UI" >> "$OUT/${P}_probe.txt"
  adb shell dumpsys gfxinfo $PKG reset >/dev/null
  for k in 1 2 3 4; do adb shell input swipe $((W*8/10)) $((H/2)) $((W*2/10)) $((H/2)) 250; sleep 1.5; done
  echo "== $1 4 swipes" >> "$OUT/${P}_probe.txt"; adb shell dumpsys gfxinfo $PKG | grep -E "Total frames|Janky frames:|50th percentile|Slow UI" >> "$OUT/${P}_probe.txt"
  adb exec-out screencap -p > "$OUT/${P}_$1.png"
}
adb logcat -c
probe off
adb shell am start -n $PKG/.MainActivity --ez uno_kiosk true >/dev/null; sleep 6
adb exec-out screencap -p > "$OUT/${P}_kiosk_just_on.png"
( adb shell screenrecord --time-limit 20 --size 600x960 /sdcard/k.mp4 ) & REC=$!
probe on
wait $REC; adb pull /sdcard/k.mp4 "$OUT/${P}_kiosk.mp4" >/dev/null 2>&1
adb shell dumpsys activity activities | grep -iE "lockTask|mLockTaskModeState|pinned" > "$OUT/${P}_locktask.txt"
adb shell dumpsys window | grep -iE "mFocusedWindow|mCurrentFocus|InsetsSource.*(statusBars|navigationBars)" | head -40 > "$OUT/${P}_window.txt"
adb logcat -d | grep -iE "uz.uno.airways|LockTask|focus|Choreographer|ANR" | tail -300 > "$OUT/${P}_log.txt"
adb logcat -d -s AndroidRuntime:E > "$OUT/${P}_crash.txt"
