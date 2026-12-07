#!/bin/bash
# Screenshots of the native app on an emulator: android_shots.sh <apk> <out dir> <prefix>
APK=$1; OUT=$2; P=$3; PKG=uz.uno.airways
mkdir -p "$OUT"
adb install -r "$APK"
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>/dev/null
adb shell settings put secure immersive_mode_confirmations confirmed
# the "small" run: display zoomed in (320 dp wide) and big system text, the worst case people actually set
if [ "$P" = small ]; then adb shell wm density 540; adb shell settings put system font_scale 1.3; fi
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0
sleep 40
adb shell input keyevent 3; sleep 5
adb shell am start -n $PKG/.MainActivity
sleep 30
tap "Wait" 2
n=0
shot(){ n=$((n+1)); adb exec-out screencap -p > "$OUT/${P}_$(printf %02d $n)_$1.png"; echo "shot $1"; }
tap(){ timeout 25 adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null 2>&1
  xy=$(python3 tools/ui_tap.py /tmp/u.xml "$1") && adb shell input tap $xy || echo "not found: $1"; sleep ${2:-4}; }
size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1); W=${size%x*}; H=${size#*x}
swipe(){ adb shell input swipe $((W*8/10)) $((H/2)) $((W*2/10)) $((H/2)) 250; sleep 5; }
shot menu; sleep 8; shot menu_video
( adb shell screenrecord --time-limit 16 --size 540x1200 /sdcard/rec.mp4 ) & REC=$!
sleep 1; for k in 1 2 3 4; do adb shell input swipe $((W*8/10)) $((H/2)) $((W*2/10)) $((H/2)) 250; sleep 3.2; done
wait $REC; adb pull /sdcard/rec.mp4 "$OUT/${P}_rec.mp4" >/dev/null 2>&1
swipe; shot swipe1; swipe; shot swipe2
[ -n "$NO_DETAIL" ] || { adb shell input tap $((W/2)) $((H*38/100)); sleep 5; shot detail; }
[ -n "$NO_DETAIL" ] || { adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot detail_scroll; }
[ -n "$NO_DETAIL" ] || { tap "add_detail" 3; shot detail_added; }
[ -n "$NO_DETAIL" ] || { adb shell input keyevent 4; sleep 3; shot after_back; }
swipe; tap "add_card" 3; shot card_added
tap "cart" 4; shot cart
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*3/10)) 300; sleep 2; shot cart_scroll
adb shell input keyevent 4; sleep 3
tap "search" 3; adb shell input text "sal"; sleep 3; shot search
adb shell input keyevent 4; sleep 2; shot search_closed
tap "cat_2" 4; shot category
tap "lang_ru" 4; shot menu_ru
tap "lang_en" 4; shot menu_en
tap "lang_uz" 3
adb shell am start -n $PKG/.MainActivity; sleep 3
tap "tab_book" 4; shot book
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot book_scroll
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot book_scroll2
tap "tab_about" 4; shot about
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot about_scroll
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot about_scroll2
tap "tab_profile" 6; shot profile
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot profile_scroll
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot profile_scroll2
tap "tab_menu" 3
tap "ai" 20; shot ai
adb shell input keyevent 4; sleep 4; shot after_ai
tap "tab_profile" 3; adb shell input keyevent 4; sleep 2; shot back_to_menu
adb shell am start -n $PKG/.MainActivity; sleep 4
adb shell rotation 2>/dev/null
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; adb shell cmd window user-rotation lock 1 2>/dev/null; sleep 7; shot landscape; adb shell input swipe $((H*70/100)) $((W/2)) $((H*30/100)) $((W/2)) 300; sleep 3; shot landscape2
adb shell settings put system user_rotation 0; adb shell cmd window user-rotation lock 0 2>/dev/null; sleep 3
# themes: switch live many times (the admin's choice arrives the same way) and check the app keeps drawing smoothly
adb shell am start -n $PKG/.MainActivity; sleep 3
tap "tab_menu" 3
adb shell dumpsys gfxinfo $PKG reset >/dev/null
( adb shell screenrecord --time-limit 30 --size 540x1200 /sdcard/threc.mp4 ) & REC=$!
sleep 1
for t in aurora boarding liquid classic liquid aurora boarding liquid aurora; do
  adb shell am start -n $PKG/.MainActivity --es uno_theme $t >/dev/null; sleep 2.2
  adb shell input swipe $((W*8/10)) $((H/2)) $((W*2/10)) $((H/2)) 250; sleep 0.8
done
wait $REC; adb pull /sdcard/threc.mp4 "$OUT/${P}_themes.mp4" >/dev/null 2>&1
adb shell dumpsys gfxinfo $PKG > "$OUT/${P}_gfx_themes.txt"
for t in classic aurora boarding liquid; do
  adb shell am start -n $PKG/.MainActivity --es uno_theme $t >/dev/null; sleep 4
  adb shell dumpsys gfxinfo $PKG reset >/dev/null
  for k in 1 2 3 4; do adb shell input swipe $((W*8/10)) $((H/2)) $((W*2/10)) $((H/2)) 250; sleep 1.5; done
  echo "== $t" >> "$OUT/${P}_gfx_per_theme.txt"; adb shell dumpsys gfxinfo $PKG | grep -E "Total frames|Janky frames:|50th percentile|90th percentile|Slow UI" >> "$OUT/${P}_gfx_per_theme.txt"
  shot theme_$t
  [ "$t" = classic ] || [ "$t" = aurora ] || { tap "cart" 3; shot theme_${t}_cart; adb shell input keyevent 4; sleep 2; }
done
adb logcat -d -s AndroidRuntime:E > "$OUT/${P}_crash.txt"
