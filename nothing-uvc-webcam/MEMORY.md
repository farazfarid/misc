# MEMORY – nothing-uvc-webcam

## 2026-12-03: erster Stand

Handy gerootet (Magisk 31.1, gepatchte `init_boot` auf a+b, Build B4.1-260907-1153).

Was gefunden und gelöst wurde, in dieser Reihenfolge:

1. `ro.usb.uvc.enabled=true` per `system.prop` → USB-Einstellungen zeigen „Webcam“.
   Kernel bindet `uvc` sauber, aber Android springt nach ~5 s auf „Keine Datenübertragung“ zurück.
   Grund: f_uvc meldet sich am Host erst an, wenn ein Programm `/dev/videoN` öffnet –
   und dafür fehlt die App `DeviceAsWebcam`.
2. App aus dem AOSP-GSI (Android 16 QPR3, `/system/priv-app/DeviceAsWebcam`, Lib aus `/system/lib64`)
   extrahiert (debugfs aus e2fsprogs).
3. Original nutzt `sharedUserId=android.uid.system` + Domain `device_as_webcam` (nur mit Plattform-Signatur).
   → `sharedUserId` entfernt, neu signiert, läuft als `priv_app`.
4. `android:singleUser="true"` braucht `INTERACT_ACROSS_USERS` → aus dem Manifest entfernt.
   Danach `/data/system/package_cache/*` löschen, sonst bleibt das alte Manifest aktiv.
5. App sucht den Knoten per `glob("/dev/video*")` → `priv_app` braucht `device dir read/watch`.
6. Schreiben auf `video_device` scheitert an MLS (App hat Kategorien c512,c768).
   → nur der Gadget-Knoten (`/sys/class/video4linux/videoN/name` = `dwc3-gadget`) bekommt
   das eigene Label `uvc_gadget_video` (mlstrustedobject) + `chmod 666`.
7. Der Receiver startet zu spät (~2,5 s) und verpasst das Erscheinen des Knotens (FileObserver).
   → `service.sh` startet `DeviceAsWebcamFgServiceImpl` selbst, sobald der Knoten da ist.

Ergebnis per Live-Test (v3 + Live-Policy + Testskript): Mac listet
„KERA-QRD_SN:<Seriennummer>“ als UVC-Kamera (1920x1080@30 MJPEG, 640x360/1280x720 nur 2 fps).

## 2026-12-03 (später): v4 Bootschleife, v5 stabil, Bild fehlt noch

- **v4 hat das Handy in Fastboot geschickt.** `sepolicy.rule` mit `type uvc_gadget_video` (neuer
  SELinux-Typ) lässt magiskinit/init beim Booten scheitern → init reboot to bootloader.
  NIE wieder neue Typen in `sepolicy.rule`. Live mit `magiskpolicy --live` ging es, beim Boot nicht.
- Rettung ohne Datenverlust: `init_boot` mit `PREINITDEVICE=` (leer) im Ramdisk-Config
  `.backup/.magisk` neu gepackt (`~/Downloads/init_boot_rescue.img`), auf init_boot_a geflasht
  → Magisk startet ohne Modul-Regeln → Regeln repariert → Original-Patch wieder geflasht.
  Magisk kopiert Modul-Regeln nach `/metadata/watchdog/magisk/sepolicy.rule` (PREINITDEVICE=sda11 = metadata).
- v5 (installiert, bootet): statt neuem Typ bekommt nur der Gadget-Knoten das Label
  `u:object_r:video_device:s0:c512,c768` (= MLS-Stufe der App). `service.sh` mit Sperre
  `/dev/uvc_webcam.lock`, weil Magisk es dreimal startete.
- Stand: Mac sieht „KERA-QRD_SN:<Seriennummer>“, die App öffnet `/dev/video2`, Host verbindet sich
  (set_alt(0,0), set_alt(1,0)), danach `mCurrentControlState is UNDEFINED` (laut Disassembly
  harmlos: SET_CUR auf das Control-Interface). Es kommt aber nie ein COMMIT
  („controls committed …“ fehlt) und kein set_alt(1,N>0) → kein Bild. Photo Booth friert ein.
- Test-Hilfen auf dem Handy: `/data/local/tmp/rec.sh` (logcat in Datei, 45 s UVC, dann zurück),
  Receiver der App ist per `pm disable …DeviceAsWebcamReceiverImpl` aus (hat nichts geändert).

## 2026-12-03 (abends): v6 – Bild kommt am Mac an ✅

- **Ursache für kein Bild:** Qualcomms UVC-Formate aus `init.qcom.usb.rc` (360p/720p nur 2 fps,
  1080p ohne Bitraten, bcdUVC 0x0110). macOS (UVCAssistant) hat das Gerät zwar gelistet, aber nie
  PROBE/COMMIT geschickt. Lösung: `service.sh` schreibt nach dem Boot eigene Formate in configfs
  (MJPEG 640x360/1280x720/1920x1080 + YUY2 640x360, je 30/15 fps, mit Bitraten), solange `uvc`
  nicht gebunden ist. Danach: STREAMON, `set_alt(1,1)`, Kamera öffnet, Photo Booth zeigt Live-Bild.
  Getestet nach Neustart mit v6.
- **Falle beim Testen:** ffmpeg aus dieser Umgebung hat keine macOS-Kamera-Berechtigung (bekommt
  auch von der FaceTime-Kamera kein Bild). ffmpeg-Hänger sind also kein Beweis. Mit Photo Booth testen.
  macOS-Logs live: `/usr/bin/log stream --predicate 'process == "UVCAssistant"'` (in zsh ist `log` ein Builtin).
- **v4-Signatur-Falle:** neues apksigner legt `DeviceAsWebcam.apk.idsig` an. Damit verwirft Android
  die System-App beim Boot („System package … no longer exists; its data will be wiped“).
  `build.sh` signiert deshalb mit `--v4-signing-enabled false`.
- `bmControls` der Kamera/Processing-Unit ist in diesem Kernel nicht schreibbar (bleibt 2 0 0 / 1 0). Egal.
- Schönheitsfehler: ueventd darf den Knoten mit Label `s0:c512,c768` nicht löschen/umlabeln
  (avc denied unlink/setattr). Funktioniert trotzdem, weil `service.sh` beim nächsten Erscheinen neu labelt.
- Durch das Neu-Installieren wurden die App-Daten gelöscht, der früher deaktivierte Receiver ist wieder an.
- Test-Hilfen liegen noch auf dem Handy in `/data/local/tmp/` (`rec.sh`, `uvcdesc.sh`, alte Zips, Logs).

## Offen

- Nur 640x360/1280x720/1080p MJPEG + 360p YUY2 getestet mit Photo Booth; andere Apps (Zoom, Meet,
  OBS) noch nicht ausprobiert.
- USB-Modus „Webcam“ über den Schalter am Handy (statt `svc usb setFunctions uvc`) mit v6 noch
  einmal von Hand bestätigen.

## 2026-12-03 (spät): funktioniert auch am Arbeits-Mac, Veröffentlichung vorbereitet

- Fabian hat es am Arbeits-Mac getestet: geht.
- Für öffentlich aufgeräumt: Seriennummer aus den Notizen entfernt, `apk/webcam.keystore` nicht
  mehr im Repo (`build.sh` erzeugt ihn), `README.md` (englisch) + `LICENSE` (Apache 2.0, wie AOSP).
- Entwürfe: `docs/medium-guide.md` (englisch), `docs/linkedin-post.md` (deutsch). Links fehlen noch.
- Offen: eigenes öffentliches Repo (z. B. `farazfarid/nothing-uvc-webcam`) + Release-Zip, nur nach OK.
