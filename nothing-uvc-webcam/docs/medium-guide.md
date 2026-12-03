# How I turned my Nothing Phone (4a) Pro into a USB webcam for my Mac

*Android has a built-in "use as webcam" mode. Nothing left it out. Here is how I added it back with a Magisk module, and the four walls I hit on the way.*

---

Since Android 14, many phones can act as a plain USB webcam: plug in the cable, pick **Webcam** in the USB menu, and your laptop sees a camera. No app on the computer, no Wi-Fi, no lag. Pixels have it. My Nothing Phone (4a) Pro doesn't.

That annoyed me, because the phone's camera is far better than any laptop webcam. So I rooted it and went looking for what was missing.

The short version: **the kernel can do it, the USB stack can do it, only one app and a few settings are missing.** The long version took a morning, two Macs and one boot loop.

> This is a hobby project, not affiliated with Nothing. It needs an unlocked bootloader and root. Unlocking wipes your phone and may affect warranty. Follow along at your own risk.

## What "Device as Webcam" actually is

Android's webcam mode has three parts:

1. **The kernel's UVC gadget** (`f_uvc`). It makes the phone show up as a USB Video Class device, the same standard every webcam uses. That's why no driver is needed on the computer.
2. **A system property**, `ro.usb.uvc.enabled`, that tells the Settings app to offer "Webcam" in the USB menu.
3. **The `DeviceAsWebcam` app** from AOSP. It opens the camera, encodes frames and pushes them into the gadget's video node.

On the Nothing Phone (4a) Pro, part 1 is there (Qualcomm even ships UVC configuration in `init.qcom.usb.rc`). Parts 2 and 3 are not.

## Step 1: Root

I patched the phone's `init_boot` image with Magisk and flashed it to both slots with `fastboot`. One tip: make sure the image comes from exactly your build number. Mine was `B4.1-260907-1153`.

## Step 2: Turn on the menu entry

A Magisk module can set system properties with a `system.prop` file:

```
ro.usb.uvc.enabled=true
```

After a reboot, "Webcam" appeared in the USB menu. I tapped it, everything greyed out for a few seconds, and then it jumped back to "No data transfer".

That jump is the first clue. The UVC gadget only announces itself to the computer **once a program opens its video node** (`/dev/videoN`). Nobody opened it, so Android gave up after a timeout.

## Step 3: Borrow the app from AOSP

The `DeviceAsWebcam` app is open source, part of AOSP. The easiest place to get a built copy is Google's **Generic System Image (GSI)**. I downloaded the Android 16 GSI, opened `system.img` with `debugfs` and pulled out:

- `/system/priv-app/DeviceAsWebcam/DeviceAsWebcam.apk`
- `/system/lib64/libjni_deviceAsWebcam.so`

Then came the first wall. The original app runs with `sharedUserId="android.uid.system"`, so it must be signed with the platform key. Nothing's platform key is, of course, not available. So I decoded the APK with `apktool`, removed `sharedUserId`, and also removed `android:singleUser="true"`, which would otherwise need a permission only system apps get. Then I re-signed it with my own key. Now it installs as an ordinary privileged app (`priv_app`).

**Gotcha:** after changing an APK in a Magisk module, delete `/data/system/package_cache/*`. Otherwise Android happily keeps using the old manifest.

## Step 4: SELinux, the second wall

The app now started but couldn't find or open the video node. Two reasons:

- It searches `/dev/video*`, and `priv_app` isn't allowed to list `/dev`. A small `sepolicy.rule` in the module fixes that.
- Even with the right permissions, writes failed because of **MLS categories**. Apps run with a level like `s0:c512,c768`, and the device node had plain `s0`.

My first fix was a new SELinux type just for the gadget node. It worked live, and after a reboot **the phone went straight into fastboot**. Magisk can add rules at boot, but adding a new *type* in a module's rule file broke init.

I got out of it without losing data by flashing a version of the Magisk-patched `init_boot` that skips module rules, fixing the rule file, and flashing the original patch back.

The working fix is boring and safe: no new type. A boot script relabels only the gadget node to `video_device` with the app's own MLS level:

```sh
chcon u:object_r:video_device:s0:c512,c768 /dev/video2
chmod 0666 /dev/video2
```

The script finds the right node by its name (`dwc3-gadget` in `/sys/class/video4linux/*/name`) and starts the app's foreground service as soon as the node appears, because the app's own broadcast receiver came a few seconds too late.

## Step 5: The Mac sees the camera, but no picture

Now my Mac listed a new camera. I picked it in Photo Booth and… the preview froze. The phone's logs showed the Mac connecting, but it never sent the command that actually starts a stream.

This was the third wall, and the interesting one. A UVC device describes itself with **descriptors**: which formats, resolutions, frame rates and bitrates it supports. I read the ones Qualcomm's config creates:

- 640×360 and 1280×720 at **2 fps**
- 1920×1080 with **no bitrate values**
- UVC version 1.1

macOS evidently didn't like that list. It enumerated the device and then just never started streaming.

The fix: rewrite the descriptors in configfs at boot, while the UVC function is not bound, with sane values (MJPEG 360p, 720p and 1080p plus uncompressed 360p, each at 30 and 15 fps, with real bitrates):

```sh
frame() { # dir width height
  mkdir -p $1
  echo $2 > $1/wWidth; echo $3 > $1/wHeight
  echo $(( $2 * $3 * 16 * 15 )) > $1/dwMinBitRate
  echo $(( $2 * $3 * 16 * 30 )) > $1/dwMaxBitRate
  echo $(( $2 * $3 * 2 ))       > $1/dwMaxVideoFrameBufferSize
  echo 333333 > $1/dwDefaultFrameInterval
  printf '333333\n666666\n' > $1/dwFrameInterval
}
```

(The full script unlinks the header and class symlinks first, creates the frames, then links everything back.)

Next attempt: the phone logged `STREAMON`, the camera opened, and **Photo Booth showed a live picture.** It survived a reboot, and it works on my work Mac too.

## Step 6: The fourth wall was my own build

After one rebuild, the app was simply gone after reboot. The log said *"System package … no longer exists; its data will be wiped"*. The cause: newer `apksigner` versions also write a **v4 signature** into a separate `.idsig` file next to the APK. With that file sitting in the system folder, Android dropped the app. Signing with `--v4-signing-enabled false` fixed it.

## Testing tip

If you test from a terminal with `ffmpeg -f avfoundation`, make sure the terminal has camera permission. Mine didn't, so ffmpeg got no frames even from the built-in FaceTime camera, and I briefly blamed the module. Photo Booth is the honest test.

## What I learned

- Missing features on Android phones are often **not missing in the kernel**, just in userspace.
- When a USB device "appears but doesn't work", **read its descriptors.** The host may be politely refusing what you offer.
- In Magisk `sepolicy.rule` files, stick to `allow` rules for existing types. New types can stop the phone from booting.
- Always keep a way back: a stock `init_boot` image and `fastboot` saved me.

## Try it

The module, build script and all notes are on GitHub: **[link]**

Tested so far: Nothing Phone (4a) Pro, Nothing OS 4.1 / Android 16, Magisk 31.1, macOS with Photo Booth. Zoom, Meet, OBS, Windows and Linux are untested; reports are welcome.
