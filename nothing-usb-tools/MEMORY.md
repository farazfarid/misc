# MEMORY – nothing-usb-tools

## 2026-12-03: v1

- Tastatur (HID): Mac erkennt sie (hidutil), ADB läuft parallel weiter. Medientasten getestet
  (Lautstärke 25 → 19 → 25). Text tippen noch NICHT am Mac geprüft (Fenster-Fokus war beim Nutzer).
- Mikrofon (UAC2): Mac zeigt Eingang „Capture Inactive“ (2 ch, 48 kHz), ffmpeg nimmt Signal auf.
  Pegel mit `say`-Testton schwankend (−22 bis −45 dB Spitze); Test mit echter Stimme steht aus.
  Grüner Mikro-Punkt am Handy, solange es an einem Computer hängt.
- Automatik nach Neustart geprüft: im ADB-Modus werden Tastatur + Mikro automatisch angehängt
  und der Ton startet.
- Ladegrenze: `charge_control_en=1` → `current_now` fiel auf 0 bei 100 %. Ob bei 80 % gestoppt
  wird, noch nicht beobachtet.
- App „USB Tools“ installiert (de.luminax.usbtools); braucht beim ersten Start Root-Freigabe in Magisk.

## 2026-12-03 (abends): Nutzer-Test

- Fabian hat getestet: „es klappt“ (App mit Root-Freigabe, Tippen, Mikro am Mac).
  Nicht im Einzelnen bestätigt: Webcam + Mikro + Tastatur gleichzeitig, Ladegrenze bei 80 %.

## Offen

- Zusammen mit Webcam-Modus (uvc + hid + uac2 an einem Kabel) noch ungetestet: das Umhängen bindet
  UDC neu, das Webcam-Modul startet die Kamera dann neu – sollte gehen, nicht bewiesen.
- Text tippen (Umlaute, @, Klammern) am Mac prüfen.
- AUTO_WEBCAM ungetestet (Standard aus).
