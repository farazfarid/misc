#!/system/bin/sh
# Magisk-"Aktion"-Knopf: zeigt den Stand
echo "USB: $(cat /sys/class/udc/*/state) / $(getprop sys.usb.config)"
sh ${0%/*}/usbtool.sh status 2>/dev/null | grep -- '->' | sed 's/.*functions\//  Funktion: /'
echo "Mikrofon: $(pgrep -f pcmout >/dev/null && echo sendet || echo aus)"
echo "Ladegrenze: $(cat /sys/class/qcom-battery/charge_control_en) (Akku $(cat /sys/class/power_supply/battery/capacity) %)"
echo; cat /data/adb/usbtools/config | grep -v '^#' | grep .
