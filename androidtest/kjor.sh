set -x
A=hjem-android/app/build/outputs/apk/debug/app-debug.apk
adb install -r $A
adb shell pm grant no.sparhell.hjem android.permission.POST_NOTIFICATIONS
adb logcat -c
for i in 1 2 3; do adb shell am force-stop no.sparhell.hjem; sleep 1; adb shell am start -W -n no.sparhell.hjem/.MainActivity | grep -E "Time|Status"; sleep 3; done
adb exec-out screencap -p > $UT/start.png
adb shell am force-stop no.sparhell.hjem; sleep 1
adb shell screenrecord --time-limit 14 /sdcard/v.mp4 & 
sleep 2; adb shell am start -n no.sparhell.hjem/.MainActivity; sleep 4
adb shell uiautomator dump /sdcard/u.xml; adb pull /sdcard/u.xml $UT/
python3 - <<'P' > /tmp/tap
import re,os
s=open(os.environ['UT']+'/u.xml').read()
m=[(re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n).groups()) for n in re.findall(r'<node[^>]*>',s) if 'nummer 2' in n]
print(m and ' '.join(map(str,[(int(m[0][0])+int(m[0][2]))//2,(int(m[0][1])+int(m[0][3]))//2])))
P
cat /tmp/tap; adb shell input tap $(cat /tmp/tap); sleep 3
wait; adb pull /sdcard/v.mp4 $UT/v.mp4
adb exec-out screencap -p > $UT/etter.png
adb shell screenrecord --time-limit 6 /sdcard/w.mp4 & sleep 1; adb shell input swipe 500 700 500 1600 300; sleep 0.6; adb exec-out screencap -p > $UT/dratt.png; wait; adb pull /sdcard/w.mp4 $UT/w.mp4
adb shell settings put system user_rotation 1; adb shell settings put system accelerometer_rotation 0; sleep 3; adb exec-out screencap -p > $UT/liggende.png
adb logcat -d | grep -E "PROVE|AndroidRuntime|Displayed no.sparhell" > $UT/logg.txt; cat $UT/logg.txt
