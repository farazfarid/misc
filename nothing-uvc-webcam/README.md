# Android "Device as Webcam" for the Nothing Phone (4a) Pro

A Magisk module that adds Android's built-in **USB webcam mode** (UVC, "Use device as webcam")
to the Nothing Phone (4a) Pro, which ships without it. Plug the phone into a Mac, choose
**Webcam** in the phone's USB settings, and it shows up as a normal camera in Photo Booth,
FaceTime and other apps. No app or driver is needed on the computer.

> Unofficial hobby project. Not affiliated with or endorsed by Nothing Technology.
> Needs an unlocked bootloader and root (Magisk). Use at your own risk.

## Status

| | |
|---|---|
| Phone | Nothing Phone (4a) Pro (`froggerpro`), Nothing OS B4.1, Android 16, Magisk 31.1 |
| Host | macOS (Photo Booth tested on two Macs) |
| Formats | MJPEG 640×360, 1280×720, 1920×1080 and YUY2 640×360, at 30 or 15 fps |
| Not yet tested | Zoom, Google Meet, OBS, Windows, Linux |

## How it works

Nothing's kernel and USB HAL already support UVC; only the userspace part is missing.
The module adds that part:

1. **`system.prop`** sets `ro.usb.uvc.enabled=true`, so the USB settings show "Webcam".
2. **AOSP `DeviceAsWebcam` app**, taken from the Android 16 QPR3 GSI. The original runs as
   `android.uid.system` and needs the platform signature, so the manifest is patched
   (no `sharedUserId`, no `singleUser`) and the app is re-signed to run as a normal `priv_app`.
3. **`sepolicy.rule`** lets `priv_app` find and open the video node. It adds no new SELinux
   types, because new types in a Magisk rule file stopped the phone from booting.
4. **`service.sh`** (runs at boot):
   - replaces Qualcomm's UVC descriptors in configfs. The stock ones offer 360p/720p at only
     2 fps and 1080p without bitrates, and macOS listed the camera but never started streaming;
   - labels the gadget node (`dwc3-gadget`) with the app's MLS level
     (`video_device:s0:c512,c768`) so the app can write to it;
   - starts the app's foreground service as soon as the node appears.

## Install

1. Root the phone with Magisk (patched `init_boot`).
2. Build the module (macOS: needs `apktool`, Android build-tools 36.1, a JDK):
   ```bash
   ./build.sh
   ```
3. Install and reboot:
   ```bash
   adb push ~/Downloads/uvc_webcam_magisk.zip /data/local/tmp/
   adb shell su -c 'magisk --install-module /data/local/tmp/uvc_webcam_magisk.zip'
   adb shell su -c 'rm -rf /data/system/package_cache/*'
   adb reboot
   ```
4. Plug in the phone, open the USB notification, choose **Webcam**, and pick the camera
   `KERA-QRD_SN:…` on the computer.

If no image appears, switch the USB mode to file transfer and back to Webcam.

## Pitfalls found on the way

- Don't sign the APK with a v4 signature: with a `.idsig` file next to it, Android drops the
  system app at boot.
- Clear `/data/system/package_cache` after any APK change, or Android keeps the old manifest.
- In webcam mode ADB is gone (only the UVC function is active).
- Testing with `ffmpeg` from a terminal without camera permission shows nothing, even for the
  built-in camera. Test with Photo Booth.

## Licence

Scripts and module files: Apache License 2.0.
`DeviceAsWebcam` and `libjni_deviceAsWebcam.so` come from the Android Open Source Project
(Apache License 2.0). The manifest is modified as described above.
