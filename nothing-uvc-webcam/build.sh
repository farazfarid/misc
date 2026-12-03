#!/bin/bash
# Baut die gepatchte DeviceAsWebcam-App neu und packt das Magisk-Modul.
# Ergebnis: ~/Downloads/uvc_webcam_magisk.zip
set -euo pipefail
cd "$(dirname "$0")"
export JAVA_HOME=/opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home
BT=~/Library/Android/sdk/build-tools/36.1.0
TMP=$(mktemp -d)

# Eigener Wegwerf-Schluessel, wird beim ersten Build erzeugt (nicht im Repo).
if [ ! -f apk/webcam.keystore ]; then
  keytool -genkeypair -keystore apk/webcam.keystore -storepass webcam123 -keypass webcam123 \
    -alias webcam -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=DeviceAsWebcam Magisk"
fi

apktool b -o "$TMP/unsigned.apk" apk/decoded
"$BT/zipalign" -f -p 4 "$TMP/unsigned.apk" "$TMP/aligned.apk"
"$BT/apksigner" sign --v4-signing-enabled false --ks apk/webcam.keystore --ks-pass pass:webcam123 \
  --out module/system/priv-app/DeviceAsWebcam/DeviceAsWebcam.apk "$TMP/aligned.apk"

rm -f ~/Downloads/uvc_webcam_magisk.zip
(cd module && zip -qr -X ~/Downloads/uvc_webcam_magisk.zip . -x '.*')
rm -rf "$TMP"
echo "OK: ~/Downloads/uvc_webcam_magisk.zip ($(grep ^version= module/module.prop))"
