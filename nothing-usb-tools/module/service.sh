#!/system/bin/sh
# Nothing USB Tools: Automatik-Schleife.
MODDIR=${0%/*}
export MODDIR
mkdir /dev/usbtools.lock 2>/dev/null || exit 0
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
sleep 5

CFGDIR=/data/adb/usbtools
mkdir -p $CFGDIR
[ -f $CFGDIR/config ] || cp $MODDIR/config.default $CFGDIR/config
LOG=$CFGDIR/log.txt
log() { echo "$(date '+%m-%d %H:%M:%S') $*" >> $LOG; }
: > $LOG
log "start"

G=/config/usb_gadget/g1
C=$G/configs/b.1
prev_state=""
cooldown=0
while true; do
  . $CFGDIR/config
  state=$(cat /sys/class/udc/*/state 2>/dev/null)

  # Ladegrenze
  want_cl=$CHARGE_LIMIT
  [ "$(cat /sys/class/qcom-battery/charge_control_en 2>/dev/null)" != "$want_cl" ] && \
    echo $want_cl > /sys/class/qcom-battery/charge_control_en 2>/dev/null

  if [ "$state" = configured ]; then
    # Frisch an einen Computer angesteckt?
    if [ "$prev_state" != configured ] && [ "$AUTO_WEBCAM" = 1 ] && \
       ! getprop sys.usb.config | grep -q uvc && [ ! -f /dev/usbtools.plugged ]; then
      touch /dev/usbtools.plugged
      log "auto webcam"
      svc usb setFunctions uvc
      cooldown=4
    fi
    touch /dev/usbtools.plugged
    if [ $cooldown -le 0 ]; then
      need=""
      [ "$AUTO_KBD" = 1 ] && [ ! -e $C/x_hid.kbd ] && need="$need kbd"
      [ "$AUTO_MIC" = 1 ] && [ ! -e $C/x_uac2.0 ] && need="$need mic"
      if [ -n "$need" ]; then
        if [ "$AUTO_KBD" = 1 ] && [ "$AUTO_MIC" = 1 ]; then what=all
        elif [ "$AUTO_KBD" = 1 ]; then what=kbd; else what=mic; fi
        log "add $what (cfg=$(getprop sys.usb.config))"
        sh $MODDIR/mic.sh stop >/dev/null
        sh $MODDIR/usbtool.sh add $what
        cooldown=3
      elif [ "$AUTO_MIC" = 1 ] && [ -e $C/x_uac2.0 ]; then
        sh $MODDIR/mic.sh status | grep -q pcmout || { log "mic start"; sh $MODDIR/mic.sh start $MIC_SOURCE >/dev/null; }
      fi
    fi
  elif [ "$state" = "not attached" ] || [ -z "$state" ]; then
    if [ -f /dev/usbtools.plugged ]; then
      # nur nach laengerem Abstecken als "abgesteckt" werten (Umschalten dauert kurz)
      gone=$((gone + 1))
      if [ $gone -ge 4 ]; then
        log "unplugged"
        rm -f /dev/usbtools.plugged
        sh $MODDIR/mic.sh stop >/dev/null
        gone=0
      fi
    fi
  fi
  [ "$state" = configured ] && gone=0
  [ $cooldown -gt 0 ] && cooldown=$((cooldown - 1))
  prev_state=$state
  sleep 1
done
