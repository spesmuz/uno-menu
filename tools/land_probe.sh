#!/bin/bash
# Phone in landscape: screenshots of the menu, a swipe, a quick double swipe, the detail and the cart.
APK=$1; OUT=$2; P=$3; PKG=uz.uno.airways
mkdir -p "$OUT"
adb install -r "$APK"
adb shell settings put secure immersive_mode_confirmations confirmed
sleep 30
adb shell am start -n $PKG/.MainActivity; sleep 25
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 8
size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1); A=${size%x*}; B=${size#*x}; W=$(( A>B?A:B )); H=$(( A>B?B:A ))
shot(){ adb exec-out screencap -p > "$OUT/${P}_$1.png"; }
shot land_menu
adb shell input swipe $((W*7/10)) $((H/2)) $((W*3/10)) $((H/2)) 250; sleep 4; shot land_swipe
( adb shell screenrecord --time-limit 8 /sdcard/d.mp4 ) & REC=$!
sleep 1; adb shell input swipe $((W*7/10)) $((H/2)) $((W*3/10)) $((H/2)) 120; sleep 0.25; adb shell input swipe $((W*7/10)) $((H/2)) $((W*3/10)) $((H/2)) 120; sleep 4
wait $REC; adb pull /sdcard/d.mp4 "$OUT/${P}_double.mp4" >/dev/null 2>&1; shot land_double
adb shell input tap $((W*42/100)) $((H/2)); sleep 4; shot land_detail
adb shell input keyevent 4; sleep 3
adb shell settings put system user_rotation 0; sleep 6; shot port_menu
adb logcat -d -s AndroidRuntime:E > "$OUT/${P}_crash.txt"
