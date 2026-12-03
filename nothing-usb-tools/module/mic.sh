#!/system/bin/sh
# mic.sh start [mic|camcorder|voice|unprocessed] | stop | status
D=${MODDIR:-/data/adb/modules/nothing_usb_tools}
PID=/dev/usbtools_mic.pid
case "$1" in
  start)
    [ -f $PID ] && kill -0 $(cat $PID) 2>/dev/null && { echo laeuft schon; exit 0; }
    PCM=$(for c in /proc/asound/card*; do grep -q UAC2 $c/id 2>/dev/null && echo /dev/snd/pcmC${c##*card}D0p; done)
    [ -z "$PCM" ] && { echo "kein UAC2-Geraet (usbtool.sh add mic?)"; exit 1; }
    nohup sh -c "CLASSPATH=$D/micpipe.dex app_process / MicPipe ${2:-mic} | $D/pcmout $PCM" >/dev/null 2>&1 &
    echo $! > $PID; echo gestartet $PCM ;;
  stop)
    pkill -f MicPipe; pkill -f pcmout; rm -f $PID; echo gestoppt ;;
  status)
    pgrep -fl "MicPipe|pcmout" || echo aus ;;
esac
