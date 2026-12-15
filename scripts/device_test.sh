#!/usr/bin/env bash
# Only create a virtual device on a fresh GitHub-hosted runner.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$PATH"
export ANDROID_SERIAL=emulator-5554
sudo setfacl -m "u:$USER:rw" /dev/kvm
system='system-images;android-35;google_apis;x86_64'
sdkmanager --install 'emulator' 'platform-tools' "$system" > "$RUNNER_TEMP/sdk.log"
echo no | avdmanager create avd -n waqtiCI -k "$system" --device pixel_5
emulator -avd waqtiCI -port 5554 -no-snapshot -no-window -gpu swiftshader_indirect -noaudio -no-boot-anim -accel on > "$RUNNER_TEMP/boot.log" 2>&1 &
trap 'adb emu kill || true' EXIT
timeout 180 adb wait-for-device
for attempt in $(seq 1 80); do
  if [[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" == "1" ]]; then break; fi
  sleep 2
done
adb shell input keyevent 82
adb shell svc power stayon true
adb install android/app/build/outputs/apk/debug/app-debug.apk
adb shell am start -W -n app.waqti.thameen/.MainActivity
python3 scripts/ui_check.py
