# nothing-uvc-webcam

Magisk-Modul, das auf dem **Nothing Phone (4a) Pro** (`froggerpro`, A069P, Nothing OS
B4.1, Android 16) den Android-Modus „Gerät als Webcam“ (UVC über USB) nachrüstet.
Nothing liefert die AOSP-App `DeviceAsWebcam` nicht mit; Kernel und USB-HAL können UVC.

## Aufbau

- `module/` – Inhalt des Magisk-Moduls (wird 1:1 gezippt)
  - `system.prop` – `ro.usb.uvc.enabled=true`
  - `system/priv-app/DeviceAsWebcam/` – gepatchte, neu signierte AOSP-App + JNI-Lib
  - `system/lib64/libjni_deviceAsWebcam.so` – JNI-Lib (aus dem AOSP-GSI)
  - `sepolicy.rule` – SELinux-Regeln für `priv_app` (NIE neue `type` hier, das bricht den Boot)
  - `service.sh` – eigene UVC-Formate in configfs, Laufzeit-Rechte, Label `video_device:s0:c512,c768`
    für den Gadget-Knoten, startet den Dienst
- `apk/decoded/` – apktool-Ausgabe der App (Manifest gepatcht), Quelle für den Build
- `apk/DeviceAsWebcam-aosp-original.apk` – Original aus `aosp_arm64-exp-CP11.251209.009.A1` (Android 16 QPR3 GSI)
- `apk/webcam.keystore` – eigener Wegwerf-Signierschlüssel (Passwort `webcam123`), nicht im Repo; `build.sh` erzeugt ihn, falls er fehlt
- `build.sh` – App neu bauen + Modul nach `~/Downloads/uvc_webcam_magisk.zip` packen

## Installieren

```
./build.sh
adb push ~/Downloads/uvc_webcam_magisk.zip /data/local/tmp/
adb shell su -c 'magisk --install-module /data/local/tmp/uvc_webcam_magisk.zip'
adb shell su -c 'rm -rf /data/system/package_cache/*'   # sonst nutzt Android die alte APK
adb reboot
```

## Stolpersteine (alle schon gelöst, siehe MEMORY.md)

- `adb shell getprop ro.usb.uvc.enabled` ist leer (SELinux); nur mit `su` lesbar.
- Im Webcam-Modus hängt ADB (nur UVC-Funktion aktiv). Zum Debuggen USB-Modus am Handy zurückstellen.
- Nach APK-Änderungen Paket-Cache löschen, sonst wird das alte Manifest benutzt.
- APK ohne v4-Signatur (`.idsig`) bauen, sonst verwirft Android die App beim Boot.
- Zum Testen am Mac Photo Booth nehmen, nicht ffmpeg (keine Kamera-Berechtigung im Agent-Kontext).
