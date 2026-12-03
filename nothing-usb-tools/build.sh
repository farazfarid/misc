#!/bin/bash
# Baut hidtype, pcmout, micpipe.dex und packt das Magisk-Modul nach ~/Downloads/usb_tools_magisk.zip
set -euo pipefail
cd "$(dirname "$0")"
SDK=~/Library/Android/sdk
NDK=$SDK/ndk/27.1.12297006/toolchains/llvm/prebuilt/darwin-x86_64/bin
$NDK/aarch64-linux-android30-clang -O2 -Wall -o module/hidtype src/hidtype.c
$NDK/aarch64-linux-android30-clang -O2 -Wall -o module/pcmout src/pcmout.c
T=$(mktemp -d)
javac --release 11 -cp $SDK/platforms/android-36/android.jar -d $T src/MicPipe.java 2>/dev/null || \
  javac -source 11 -target 11 -cp $SDK/platforms/android-36/android.jar -d $T src/MicPipe.java
$SDK/build-tools/36.1.0/d8 --min-api 30 --output $T $T/MicPipe.class
cp $T/classes.dex module/micpipe.dex
rm -rf $T
rm -f ~/Downloads/usb_tools_magisk.zip
(cd module && zip -qr -X ~/Downloads/usb_tools_magisk.zip . -x '.*')
echo "OK: ~/Downloads/usb_tools_magisk.zip ($(grep ^version= module/module.prop))"
