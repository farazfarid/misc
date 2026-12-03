#!/bin/bash
# Baut die USB-Tools-App ohne Gradle: aapt2 + javac + d8 + apksigner -> app/usbtools.apk
set -euo pipefail
cd "$(dirname "$0")"
SDK=~/Library/Android/sdk; BT=$SDK/build-tools/36.1.0; JAR=$SDK/platforms/android-36/android.jar
T=$(mktemp -d)
$BT/aapt2 link -o $T/base.apk -I $JAR --manifest AndroidManifest.xml
mkdir $T/cls
javac -source 11 -target 11 -nowarn -cp $JAR -d $T/cls $(find src -name '*.java') 2>&1 | grep -v -E "warning|^Note" || true
$BT/d8 --min-api 30 --lib $JAR --output $T $(find $T/cls -name '*.class')
(cd $T && zip -q base.apk classes.dex)
$BT/zipalign -f -p 4 $T/base.apk $T/aligned.apk
[ -f debug.keystore ] || keytool -genkeypair -keystore debug.keystore -storepass usbtools -keypass usbtools \
  -alias usbtools -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=USB Tools" >/dev/null 2>&1
$BT/apksigner sign --v4-signing-enabled false --ks debug.keystore --ks-pass pass:usbtools --out usbtools.apk $T/aligned.apk
rm -rf $T
echo "OK: app/usbtools.apk"
