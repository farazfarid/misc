#!/system/bin/sh
# DeviceAsWebcam auf Nothing Phone (4a) Pro:
# 1. gibt der App ihre Laufzeit-Rechte,
# 2. sobald der USB-Webcam-Knoten (dwc3-gadget) erscheint: nur diesen Knoten
#    fuer die App freigeben (MLS-Stufe der App, s0:c512,c768) und den Kameradienst starten.
#    Die App selbst verpasst den Knoten, weil sie zu spaet startet.
# Nur eine Instanz: mehrere Schleifen starten den Dienst mehrfach und die
# UVC-Steuerbefehle des Hosts landen dann beim falschen Listener.
mkdir /dev/uvc_webcam.lock 2>/dev/null || exit 0
until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done

# Qualcomms UVC-Formate (init.qcom.usb.rc) bieten 360p/720p nur mit 2 fps und 1080p ohne
# Bitraten; macOS startet damit nie den Stream (Photo Booth friert ein). Deshalb eigene
# Formate (MJPEG 360p/720p/1080p + YUY2 360p, je 30/15 fps), solange uvc nicht gebunden ist.
F=/config/usb_gadget/g1/functions/uvc.0
S=$F/streaming
frame() { # verzeichnis breite hoehe
  mkdir -p $1
  echo $2 > $1/wWidth; echo $3 > $1/wHeight
  echo $(( $2 * $3 * 16 * 15 )) > $1/dwMinBitRate
  echo $(( $2 * $3 * 16 * 30 )) > $1/dwMaxBitRate
  echo $(( $2 * $3 * 2 )) > $1/dwMaxVideoFrameBufferSize
  echo 333333 > $1/dwDefaultFrameInterval
  printf '333333\n666666\n' > $1/dwFrameInterval
}
i=0; while [ ! -d $S/header/h ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done
until ! getprop sys.usb.config | grep -q uvc; do sleep 2; done
if [ -d $S/header/h ]; then
  for c in fs hs ss; do rm -f $S/class/$c/h; done
  rm -f $S/header/h/u $S/header/h/m
  frame $S/mjpeg/m/360p 640 360
  frame $S/mjpeg/m/720p 1280 720
  frame $S/mjpeg/m/1080p 1920 1080
  frame $S/uncompressed/u/360p 640 360
  rmdir $S/uncompressed/u/720p 2>/dev/null
  echo 1 > $S/mjpeg/m/bDefaultFrameIndex
  echo 1 > $S/uncompressed/u/bDefaultFrameIndex
  ln -s $S/uncompressed/u $S/header/h/u
  ln -s $S/mjpeg/m $S/header/h/m
  for c in fs hs ss; do ln -s $S/header/h $S/class/$c/h; done
fi
PKG=com.android.DeviceAsWebcam
pm grant $PKG android.permission.CAMERA
pm grant $PKG android.permission.POST_NOTIFICATIONS
last=""
while true; do
  node=""
  for n in /sys/class/video4linux/video*; do
    case "$(cat "$n/name" 2>/dev/null)" in
      *dwc3*|*gadget*) node="/dev/${n##*/}" ;;
    esac
  done
  if [ -n "$node" ] && [ "$node" != "$last" ]; then
    chmod 0666 "$node"
    chcon u:object_r:video_device:s0:c512,c768 "$node"
    sleep 0.3
    am start-foreground-service -n $PKG/com.android.deviceaswebcam.DeviceAsWebcamFgServiceImpl >/dev/null 2>&1
  fi
  last="$node"
  sleep 0.3
done
