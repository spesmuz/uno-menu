#!/bin/bash
# Screenshots of the OLD (WebView) app for comparison: web_shots.sh <apk> <out dir> <prefix>
APK=$1; OUT=$2; P=$3; PKG=uz.uno.airways
mkdir -p "$OUT"
sleep 40; adb shell input keyevent 3; sleep 5
adb install -r "$APK"
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>/dev/null
adb shell am start -n $PKG/.MainActivity
sleep 45
n=0
shot(){ n=$((n+1)); adb exec-out screencap -p > "$OUT/${P}_$(printf %02d $n)_$1.png"; echo "shot $1"; }
dump(){ adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml /tmp/u.xml >/dev/null 2>&1; }
tap(){ dump; xy=$(python3 tools/ui_tap.py /tmp/u.xml "$1") && adb shell input tap $xy || echo "not found: $1"; sleep ${2:-4}; }
size=$(adb shell wm size | grep -o '[0-9]*x[0-9]*' | tail -1); W=${size%x*}; H=${size#*x}
swipe(){ adb shell input swipe $((W*8/10)) $((H*45/100)) $((W*2/10)) $((H*45/100)) 300; sleep 5; }
tap "Wait" 2
shot menu; sleep 8; shot menu_video
dump; cp /tmp/u.xml "$OUT/${P}_menu.xml"
swipe; shot swipe1
adb shell input tap $((W/2)) $((H*40/100)); sleep 5; shot detail
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot detail_scroll
dump; cp /tmp/u.xml "$OUT/${P}_detail.xml"
adb shell input keyevent 4; sleep 3; shot after_back
tap "qo'shish" 3; shot added
tap "so'm" 4; shot cart
dump; cp /tmp/u.xml "$OUT/${P}_cart.xml"
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*3/10)) 300; sleep 2; shot cart_scroll
adb shell input keyevent 4; sleep 3
tap "Bron" 5; shot book
dump; cp /tmp/u.xml "$OUT/${P}_book.xml"
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot book_scroll
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot book_scroll2
tap "UNO" 5; shot about
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot about_scroll
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot about_scroll2
tap "Profil" 6; shot profile
dump; cp /tmp/u.xml "$OUT/${P}_profile.xml"
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot profile_scroll
adb shell input swipe $((W/2)) $((H*8/10)) $((W/2)) $((H*2/10)) 300; sleep 2; shot profile_scroll2
tap "Menyu" 4
tap "AI" 10; shot ai
