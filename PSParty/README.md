# PS Party

Menüleisten-App für macOS, mit der du PlayStation-Party-Voice-Chats am Mac
nutzt, ganz ohne PS4 oder PS5 und ohne Emulator.

## Wie das funktioniert

Sony hat keinen Party-Chat-Client für macOS. Party-Voice gibt es ohne
Konsole nur in der **PlayStation App** fürs Handy. PS Party startet genau
diese offizielle Android-App nativ am Mac, über
[Mac.apk](https://github.com/kksimp/Mac.apk), das Android-Apps direkt auf
Apple Silicon ausführt.

Damit Login, Party, Mikrofon und Headset funktionieren, braucht Mac.apk
einige Fixes. Die liegen im privaten Fork
[farazfarid/Mac.apk-PSParty](https://github.com/farazfarid/Mac.apk-PSParty).

## Was PS Party beim Start macht

1. **Mac.apk** auf Updates prüfen. Gibt es eine neue Version, wird sie mit
   den PS-Fixes zusammengeführt, gebaut und installiert (ca. 10 Minuten).
   Kollidiert sie mit den Fixes, bleibt die alte Version und du bekommst
   eine Mitteilung.
2. **Aurora Store** (Google-Play-Client aus F-Droid) auf Updates prüfen und
   eine neue Version nach Prüfsummen-Check installieren.
3. **PS App** mit der Version bei Google Play vergleichen. Gibt es eine
   neue, öffnet sich Aurora Store: dort auf Aktualisieren tippen und mit
   Touch ID bestätigen (Mac.apk verlangt das bei jeder Store-Installation).
   Danach startet die PS App von selbst.
4. Die **PS App** öffnen.

Zusätzlich prüft ein Hintergrunddienst alle 3 Stunden auf Mac.apk-Updates
(siehe Fork, `scripts/psparty_autoupdate_install.sh`).

## Menü

- PS App öffnen / zeigen
- Nach Updates suchen
- Aurora Store öffnen
- Beim Anmelden starten
- PS App beim Start öffnen
- Update-Log anzeigen

## Einrichtung (einmalig)

1. Mac.apk-Fork bauen und installieren (im Fork:
   `MACAPK_FORCE_INSTALL=1 scripts/rebuild_and_run.sh --promote`) und die
   PS App darin installieren.
2. Aurora Store in Mac.apk installieren und einmal einrichten: oben rechts
   auf **More** → **Spoof manager** → **Device** → **Pixel Tablet**, Aurora
   neu starten und **Anonymous** anmelden.
3. PS Party bauen und installieren:

   ```bash
   Scripts/make_app_bundle.sh --install
   ```

## Gut zu wissen

- Das eingebaute MacBook-Mikrofon liefert bei zugeklapptem Deckel nur
  Stille. Nimm dann ein externes Mikro oder BlackHole.
- Mac.apk-Apps nie über ein offizielles Mac.apk-Update aktualisieren, das
  würde die PS-Fixes entfernen. Das macht PS Party.
