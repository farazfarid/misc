# LinkedIn-Post (Entwurf)

Mein Nothing Phone ist jetzt meine Webcam. Per USB-Kabel, ohne App am Mac.

Android hat seit Version 14 einen eingebauten Webcam-Modus. Pixel-Handys haben ihn, mein Nothing Phone (4a) Pro nicht.

Also habe ich nachgeschaut, was fehlt. Ergebnis: Der Kernel kann es, der USB-Stack kann es. Es fehlten nur eine App und ein paar Einstellungen.

Was ich gebaut habe: ein Magisk-Modul, das die Open-Source-App „DeviceAsWebcam“ aus Android nachrüstet.

Die vier Hürden auf dem Weg:
1. Die Original-App braucht die Systemsignatur des Herstellers. Lösung: Manifest anpassen, selbst signieren.
2. SELinux. Mein erster Ansatz hat das Handy in den Bootloader geschickt. Daten gerettet, Lösung neu gebaut.
3. Der Mac hat die Kamera erkannt, aber kein Bild angefordert. Grund: Die vorinstallierten Video-Formate boten 2 Bilder pro Sekunde an. Mit eigenen Formaten kam das Bild.
4. Eine neuere Signatur-Datei hat dafür gesorgt, dass Android die App beim Neustart gelöscht hat.

Was ich daraus mitnehme: Wenn ein Gerät „erkannt wird, aber nicht funktioniert“, lohnt sich ein Blick darauf, was es dem anderen Gerät eigentlich anbietet.

Den ganzen Weg habe ich auf Medium aufgeschrieben, Code und Modul liegen offen auf GitHub:
Medium: [Link]
GitHub: [Link]

Hobbyprojekt, nicht von Nothing. Braucht Root, also nur, wenn du weißt, was du tust.

#Android #Nothing #OpenSource #Engineering
