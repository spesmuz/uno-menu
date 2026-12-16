#!/bin/bash
# Promo material: the app in Russian, full-size stills + screen recordings. promo_shots.sh <apk> <out dir>
APK=$1; OUT=$2; PKG=uz.uno.airways; mkdir -p "$OUT"
adb install -r "$APK"; adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>/dev/null
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0
sleep 40; adb shell input keyevent 3; sleep 5
adb shell am start -n $PKG/.MainActivity; sleep 35
size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1); W=${size%x*}; H=${size#*x}
n=0
shot(){ n=$((n+1)); adb exec-out screencap -p > "$OUT/$(printf %02d $n)_$1.png"; echo "shot $1"; }
tap(){ timeout 25 adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null 2>&1
  xy=$(python3 tools/ui_tap.py /tmp/u.xml "$1") && adb shell input tap $xy || echo "not found: $1"; sleep ${2:-4}; }
swipe(){ adb shell input swipe $((W*8/10)) $((H/2)) $((W*2/10)) $((H/2)) 300; sleep ${1:-4}; }
up(){ adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*3/10)) 400; sleep 3; }
rec(){ ( adb shell screenrecord --time-limit $2 --bit-rate 12000000 /sdcard/r.mp4 ) & RP=$!; sleep 1; }
recend(){ wait $RP; adb pull /sdcard/r.mp4 "$OUT/rec_$1.mp4" >/dev/null 2>&1; echo "rec $1"; }
tap "lang_ru" 6; shot menu; sleep 6; shot menu_b
rec menu 16; for k in 1 2 3 4; do swipe 3.3; done; recend menu
shot menu_c
tap "Напитки" 5; shot drinks; swipe; shot drinks2
rec drinks 10; tap "Энергетики" 4; tap "Минеральная вода" 4; recend drinks
tap "Напитки" 4
tap "Alco" 5; shot alco; swipe; shot alco2
rec alco 12; tap "Вина" 4; tap "Виски" 4; recend alco
tap "Alco" 4
adb shell input tap $((W/2)) $((H*42/100)); sleep 6; shot detail
rec detail 10; sleep 2; up; sleep 3; recend detail
shot detail2; up; shot detail3
adb shell input keyevent 4; sleep 4
tap "add_card" 3; swipe; tap "add_card" 3; tap "cart" 5; shot cart; up; shot cart2
adb shell input keyevent 4; sleep 3
tap "Бронь" 6; shot book; up; shot book2; up; shot book3
tap "UNO" 6; shot about; up; shot about2; up; shot about3
tap "Профиль" 6; shot profile; up; shot profile2; up; shot profile3
tap "Меню" 4
tap "ai" 25; shot ai
adb shell input keyevent 4; sleep 3
adb logcat -d -s AndroidRuntime:E > "$OUT/crash.txt"
