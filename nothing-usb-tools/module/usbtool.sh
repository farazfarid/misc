#!/system/bin/sh
# usbtool: haengt HID-Tastatur und/oder UAC2-Mikrofon an die aktuelle USB-Konfiguration.
# Aufruf: usbtool.sh add kbd|mic|all  |  usbtool.sh del  |  usbtool.sh status
G=/config/usb_gadget/g1
C=$G/configs/b.1
UDC=$(ls /sys/class/udc | head -1)

mk_kbd() {
  F=$G/functions/hid.kbd
  [ -d $F ] && return
  mkdir $F
  echo 1 > $F/protocol
  echo 1 > $F/subclass
  echo 9 > $F/report_length
  # Standard-Boot-Tastatur + Consumer-Control (Report-ID 1 Tastatur, 2 Medientasten)
  printf '\x05\x01\x09\x06\xa1\x01\x85\x01\x05\x07\x19\xe0\x29\xe7\x15\x00\x25\x01\x75\x01\x95\x08\x81\x02\x95\x01\x75\x08\x81\x01\x95\x06\x75\x08\x15\x00\x25\x65\x05\x07\x19\x00\x29\x65\x81\x00\xc0\x05\x0c\x09\x01\xa1\x01\x85\x02\x15\x00\x26\xff\x03\x19\x00\x2a\xff\x03\x75\x10\x95\x01\x81\x00\xc0' > $F/report_desc
}

mk_mic() {
  F=$G/functions/uac2.0
  # Nur Richtung Handy -> Computer (Mikrofon); keine Lautsprecher-Richtung.
  echo 0 > $F/c_chmask 2>/dev/null
  echo 3 > $F/p_chmask
  echo 48000 > $F/p_srate
  echo 2 > $F/p_ssize
  echo "Nothing Phone Mikrofon" > $F/function_name 2>/dev/null
}

relink() { # $@ = funktionen die verlinkt sein sollen (zusaetzlich zu den bestehenden)
  echo "" > $G/UDC 2>/dev/null
  for f in "$@"; do [ -e $C/x_$f ] || ln -s $G/functions/$f $C/x_$f; done
  echo $UDC > $G/UDC
}

case "$1" in
  add)
    case "$2" in
      kbd) mk_kbd; relink hid.kbd ;;
      mic) mk_mic; relink uac2.0 ;;
      all) mk_kbd; mk_mic; relink hid.kbd uac2.0 ;;
    esac ;;
  del)
    echo "" > $G/UDC
    rm -f $C/x_*
    rmdir $G/functions/hid.kbd 2>/dev/null
    echo $UDC > $G/UDC ;;
  status)
    ls -l $C | grep -- '->'; ls /dev/hidg* 2>/dev/null; cat /proc/asound/cards ;;
esac
