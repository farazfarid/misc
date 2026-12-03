# nothing-usb-tools

Magisk-Modul + kleine App für das **Nothing Phone (4a) Pro** (gerootet, siehe `../nothing-uvc-webcam`):
Das Handy wird am Computer zusätzlich zu einer **USB-Tastatur (HID)** und einem **USB-Mikrofon (UAC2)**,
plus Automatiken (Ladegrenze 80 %, optional automatischer Webcam-Modus). Läuft neben dem Webcam-Modul.

## Aufbau

- `src/hidtype.c` – tippt Text (deutsches Mac-Layout), Kürzel, Medientasten über `/dev/hidg0`
- `src/pcmout.c` – schreibt rohe PCM (48 kHz, Stereo, S16) per ALSA-ioctl ins UAC2-Gadget
- `src/MicPipe.java` – nimmt das Handy-Mikrofon per `AudioRecord` auf (läuft per `app_process` als root)
- `module/` – Magisk-Modul (`nothing_usb_tools`)
  - `usbtool.sh` – hängt `hid.kbd` / `uac2.0` als `x_*`-Links an `configs/b.1` (UDC kurz ab- und anbinden)
  - `mic.sh` – startet/stoppt `MicPipe | pcmout`
  - `service.sh` – Automatik-Schleife (jede Sekunde): Links nachziehen, Mikro starten/stoppen, Ladegrenze
  - `system/bin/usbtools` – Kommandozeile (`usbtools type "…"`, `key cmd+space`, `media playpause`, `set NAME WERT`)
  - `config.default` → `/data/adb/usbtools/config`, Log in `/data/adb/usbtools/log.txt`
- `app/` – „USB Tools“-App (Stream Deck), ohne Gradle gebaut (`app/build.sh`), ruft `su -c usbtools …`
- `build.sh` – baut Binaries und `~/Downloads/usb_tools_magisk.zip`

## Installieren

```
./build.sh && app/build.sh
adb push ~/Downloads/usb_tools_magisk.zip /data/local/tmp/
adb shell su -c 'magisk --install-module /data/local/tmp/usb_tools_magisk.zip'
adb install -r app/usbtools.apk
adb reboot
```

## Fakten / Stolpersteine

- Kernel hat `USB_CONFIGFS_F_HID` und `F_UAC2` fest eingebaut; Qualcomm legt `uac2.0` schon an.
- HID-Report-Descriptor mit Report-IDs → `report_length=9` (8 reicht nicht).
- `uac2.0`: `c_chmask=0` (nur Mikro, kein Lautsprecher). Name am Mac bleibt „Capture Inactive“
  (Kernel 6.6 hat keine Namens-Attribute).
- Mikro-Quelle `unprocessed` ist deutlich lauter als `mic` (Rauschfilter).
- Ladegrenze: `/sys/class/qcom-battery/charge_control_en=1` nutzt die vorhandenen Schwellen 70/80 %.
- Tipp-Tests am Mac nur, wenn ein Testfenster sicher vorne ist (HID tippt ins aktive Fenster).
