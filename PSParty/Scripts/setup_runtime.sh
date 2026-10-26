#!/bin/bash
# One-time setup for PS Party: installs Google's official Android emulator
# plus a Play Store system image into PS Party's own folder, and creates the
# virtual phone ("AVD") the app boots. Safe to re-run; it only fills gaps.
set -euo pipefail

SUPPORT_DIR="${HOME}/Library/Application Support/PSParty"
SDK_ROOT="${SUPPORT_DIR}/sdk"
AVD_HOME="${SUPPORT_DIR}/avd"
AVD_NAME="PSParty"
API_LEVEL="34"

case "$(uname -m)" in
    arm64) ABI="arm64-v8a" ;;
    x86_64) ABI="x86_64" ;;
    *) echo "Nicht unterstützte CPU: $(uname -m)"; exit 1 ;;
esac
SYSTEM_IMAGE="system-images;android-${API_LEVEL};google_apis_playstore;${ABI}"

echo "== PS Party Einrichtung =="
echo "Installiert nach: ${SUPPORT_DIR}"
echo "Ohne vorhandenes Android Studio: ca. 2 GB Download und 6-8 GB Speicher."
echo

# Android Studio's SDK already has everything we need on many Macs. Reusing
# it saves a 2 GB download and the license prompts the user accepted there.
STUDIO_SDK="${HOME}/Library/Android/sdk"
has_runtime() {
    [ -x "$1/emulator/emulator" ] && [ -x "$1/platform-tools/adb" ] \
        && [ -d "$1/system-images/android-${API_LEVEL}/google_apis_playstore/${ABI}" ]
}

mkdir -p "${SUPPORT_DIR}" "${AVD_HOME}"

if [ ! -e "${SDK_ROOT}" ] && has_runtime "${STUDIO_SDK}"; then
    echo "== Vorhandenes Android-SDK gefunden =="
    echo "Nutze ${STUDIO_SDK}, es wird nichts heruntergeladen."
    ln -s "${STUDIO_SDK}" "${SDK_ROOT}"
fi

if ! has_runtime "${SDK_ROOT}"; then
    if ! command -v brew >/dev/null 2>&1; then
        echo "Homebrew fehlt. Installiere es zuerst von https://brew.sh und starte die Einrichtung dann erneut."
        exit 1
    fi

    # sdkmanager is a Java tool; a private JDK keeps us independent of
    # whatever Java the user may or may not have.
    brew list openjdk@17 >/dev/null 2>&1 || brew install openjdk@17
    brew list --cask android-commandlinetools >/dev/null 2>&1 || brew install --cask android-commandlinetools

    export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
    SDKMANAGER="$(brew --prefix)/bin/sdkmanager"

    mkdir -p "${SDK_ROOT}"
    export ANDROID_SDK_ROOT="${SDK_ROOT}"
    export ANDROID_HOME="${SDK_ROOT}"

    echo
    echo "== Android SDK Lizenzen =="
    echo "Google verlangt, dass du die Lizenzen selbst bestätigst (mit 'y')."
    "${SDKMANAGER}" --sdk_root="${SDK_ROOT}" --licenses

    echo
    echo "== Emulator, ADB und Play-Store-Image installieren =="
    "${SDKMANAGER}" --sdk_root="${SDK_ROOT}" "platform-tools" "emulator" "platforms;android-${API_LEVEL}" "${SYSTEM_IMAGE}"
fi

# Written by hand instead of with avdmanager: it's only two small files, and
# it spares us avdmanager's device list and SDK-location quirks.
if [ ! -f "${AVD_HOME}/${AVD_NAME}.ini" ]; then
    echo
    echo "== Virtuelles Telefon anlegen =="
    mkdir -p "${AVD_HOME}/${AVD_NAME}.avd"
    cat > "${AVD_HOME}/${AVD_NAME}.ini" <<INI
avd.ini.encoding=UTF-8
path=${AVD_HOME}/${AVD_NAME}.avd
target=android-${API_LEVEL}
INI
    cat > "${AVD_HOME}/${AVD_NAME}.avd/config.ini" <<INI
AvdId=${AVD_NAME}
avd.ini.displayname=PS Party
avd.ini.encoding=UTF-8
abi.type=${ABI}
hw.cpu.arch=$([ "${ABI}" = "arm64-v8a" ] && echo arm64 || echo x86_64)
hw.cpu.ncore=4
image.sysdir.1=system-images/android-${API_LEVEL}/google_apis_playstore/${ABI}/
tag.id=google_apis_playstore
tag.display=Google Play
PlayStore.enabled=true
hw.lcd.width=1080
hw.lcd.height=2400
hw.lcd.density=420
INI
fi

CONFIG="${AVD_HOME}/${AVD_NAME}.avd/config.ini"

# Replaces a key in config.ini or appends it if missing.
set_config() {
    local key="$1" value="$2"
    if grep -q "^${key}[[:space:]]*=" "${CONFIG}"; then
        sed -i '' "s|^${key}[[:space:]]*=.*|${key}=${value}|" "${CONFIG}"
    else
        echo "${key}=${value}" >> "${CONFIG}"
    fi
}

set_config "hw.audioInput" "yes"
set_config "hw.audioOutput" "yes"
set_config "hw.keyboard" "yes"
set_config "hw.ramSize" "4096"
set_config "hw.gpu.enabled" "yes"
set_config "hw.gpu.mode" "auto"
set_config "disk.dataPartition.size" "8G"
set_config "showDeviceFrame" "no"

echo
echo "== Fertig =="
echo "Klicke jetzt im PS-Party-Menü auf 'Party starten'."
echo "Beim ersten Start: im Play Store mit deinem Google-Konto anmelden und die PlayStation App installieren."
