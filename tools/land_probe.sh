#!/bin/bash
# Phone in landscape: screenshots of the menu, a swipe, a quick double swipe, the detail and the cart.
APK=$1; OUT=$2; P=$3; PKG=uz.uno.airways
mkdir -p "$OUT"
adb install -r "$APK"
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings put global hide_error_dialogs 1; adb shell pm disable-user --user 0 com.google.android.apps.nexuslauncher >/dev/null 2>&1
sleep 30
adb shell am start -n $PKG/.MainActivity; sleep 25; adb shell input keyevent 4 >/dev/null; adb shell am start -n $PKG/.MainActivity; sleep 5; adb logcat -c
# portrait first: plain swipe, a swipe that starts on the side card, a quick double swipe
pshot(){ adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1; adb exec-out screencap -p > "$OUT/${P}_p_$1.png"; }
PW=1080; PH=2400
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
sleep 8; pshot 0
adb shell input swipe $((PW*6/10)) $((PH*45/100)) $((PW*2/10)) $((PH*45/100)) 250; sleep 3; pshot 1_swipe
adb shell input swipe $((PW*95/100)) $((PH*45/100)) $((PW*30/100)) $((PH*45/100)) 250; sleep 3; pshot 2_from_side
adb shell input swipe $((PW*7/10)) $((PH*45/100)) $((PW*2/10)) $((PH*45/100)) 120; sleep 0.3; adb shell input swipe $((PW*7/10)) $((PH*45/100)) $((PW*2/10)) $((PH*45/100)) 120; sleep 3; pshot 3_double
adb shell input tap $((PW*92/100)) $((PH*45/100)); sleep 3; pshot 4_tap_side
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; adb shell wm user-rotation lock 1 2>/dev/null; adb emu rotate; sleep 10   # the app follows the sensor (fullSensor): turn the emulator itself
adb exec-out screencap -p > /tmp/r.png
read W H < <(python3 -c "import struct;d=open('/tmp/r.png','rb').read(24);print(*struct.unpack('>II',d[16:24]))")
echo "screen $W x $H" > "$OUT/${P}_size.txt"
shot(){ adb exec-out screencap -p > "$OUT/${P}_$1.png"; }
shot land_menu
adb shell input swipe $((W*7/10)) $((H/2)) $((W*3/10)) $((H/2)) 250; sleep 4; shot land_swipe
( adb shell screenrecord --time-limit 8 /sdcard/d.mp4 ) & REC=$!
sleep 1; adb shell input swipe $((W*7/10)) $((H/2)) $((W*3/10)) $((H/2)) 120; sleep 0.25; adb shell input swipe $((W*7/10)) $((H/2)) $((W*3/10)) $((H/2)) 120; sleep 4
wait $REC; adb pull /sdcard/d.mp4 "$OUT/${P}_double.mp4" >/dev/null 2>&1; shot land_double
adb shell input tap $((W*42/100)) $((H/2)); sleep 4; shot land_detail
adb shell input keyevent 4; sleep 3
adb emu rotate; adb emu rotate; adb emu rotate; adb shell wm user-rotation lock 0 2>/dev/null; adb shell settings put system user_rotation 0; sleep 6; shot port_menu
adb logcat -d -s UNOSWIPE:D > "$OUT/${P}_swipe.txt"
adb logcat -d -s AndroidRuntime:E > "$OUT/${P}_crash.txt"
