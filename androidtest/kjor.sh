
P=no.sparhell.hjem
start() { adb install -r $1 >/dev/null; adb shell pm grant $P android.permission.POST_NOTIFICATIONS; for i in 1 2 3 4 5 6; do adb shell am force-stop $P; sleep 2; echo "$2 $(adb shell am start -W -n $P/.MainActivity | grep TotalTime)"; sleep 4; done; }
start /tmp/ny.apk oppvarming; start /tmp/gammel.apk GAMMEL; start /tmp/ny.apk NY; start /tmp/gammel.apk GAMMEL; start /tmp/ny.apk NY
adb logcat -c; adb shell am force-stop $P; sleep 1; adb shell am start -W -n $P/.MainActivity; sleep 12
trykk() { rm -f /tmp/u.xml; adb shell uiautomator dump /sdcard/u.xml; adb pull /sdcard/u.xml /tmp/u.xml; python3 - "$1" "$2" <<'PP' > /tmp/tap
import re,sys
s=open('/tmp/u.xml').read()
n=[x for x in re.findall(r'<node[^>]*>',s) if sys.argv[1] in x]
i=int(sys.argv[2])
if n:
    a=list(map(int,re.search(r'bounds="\\[(\d+),(\d+)\\]\\[(\d+),(\d+)\\]"',n[i]).groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2)
PP
echo "tap $1: $(cat /tmp/tap)"; [ -s /tmp/tap ] && adb shell input tap $(cat /tmp/tap); }
adb shell input swipe 500 1900 500 500 400; sleep 2
adb shell log -t PROVE "--- kryss"; trykk "nummer 2" -1; sleep 3
adb shell log -t PROVE "--- slett"; trykk "Slett" 1; sleep 3
adb shell log -t PROVE "--- angre"; trykk "Angre" -1; sleep 3
adb shell log -t PROVE "--- dra"; adb shell input swipe 500 500 500 2000 300; sleep 1; adb shell input swipe 500 500 500 1900 400; sleep 3
adb shell log -t PROVE "--- snu"; adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 5
echo "lever: $(adb shell pidof $P)"
adb logcat -d | grep -E "PROVE|FATAL|AndroidRuntime: (java|kotlin|\s+at)" | cut -c1-160
