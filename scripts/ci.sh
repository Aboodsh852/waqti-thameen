#!/usr/bin/env bash
# Build and test on GitHub instead of this laptop.
#   scripts/ci.sh        snapshot of the working tree -> GitHub -> results in .ci/ (pictures, logs, unsigned APK)
#   scripts/ci.sh device the same snapshot on an Android emulator at GitHub (graphics, PDF, frame times) -> .ci-device/
#   scripts/ci.sh sign   signs the APK with this laptop's development key (the same key as 0.2) -> ../Waqti-<version>.apk
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-}" = sign ]; then
  v=$(sed -nE "s/.*versionName '([^']+)'.*/\1/p" android/app/build.gradle)
  BT="$LOCALAPPDATA/Android/Sdk/build-tools/36.0.0"; out="../Waqti-$v.apk"
  "$BT/zipalign.exe" -f -p 4 .ci/build/app-release-unsigned.apk .ci/aligned.apk
  "$BT/apksigner.bat" sign --ks "$USERPROFILE/.android/debug.keystore" --ks-pass pass:android --ks-key-alias androiddebugkey --key-pass pass:android --out "$out" .ci/aligned.apk
  "$BT/apksigner.bat" verify --print-certs "$out" | grep SHA-256; ls -la "$out"; exit 0
fi
run=${1:-run}; out=.ci; [ "$run" = run ] || out=.ci-$run
export GIT_INDEX_FILE="$(mktemp -u)"
git read-tree HEAD; git add -A 2>/dev/null
bad=$(git ls-files | grep -E '(^|/)(Admin\.txt|\.dev\.vars|.*\.jks|.*\.keystore)$' || true)
[ -z "$bad" ] || { echo "REFUSED, secret files in snapshot: $bad"; exit 1; }
sha=$(git commit-tree "$(git write-tree)" -p HEAD -m "ci snapshot"); rm -f "$GIT_INDEX_FILE"; unset GIT_INDEX_FILE
git push -qf origin "$sha:refs/heads/ci/$run"; echo "sent $sha"
for i in $(seq 1 120); do
  sleep 20
  git fetch -q --depth 1 origin +refs/heads/ci-results:refs/ci/results 2>/dev/null || continue
  msg=$(git log -1 --format=%s refs/ci/results); case "$msg" in "$sha"*) break;; *) msg=;; esac
done
[ -n "${msg:-}" ] || { echo "no result yet: see the repository's Actions tab"; exit 1; }
rm -rf "$out"; mkdir "$out"; git archive refs/ci/results | tar -x -C "$out"
echo "$msg"; grep -hE "^e: |went wrong|FAILED|AssertionError" -A2 .ci/build/build.txt .ci/shots/walk.txt | head -60 || true; cat .ci/shots/missing*.txt 2>/dev/null || true
