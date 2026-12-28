#!/usr/bin/env bash
# Builds and tests the iPhone app on a Mac at GitHub: snapshot of the working tree -> ios/run -> results in .ci-ios/
#   scripts/ios.sh archive   only the archive for the App Store, built and checked without the keys (appstore.yml)
set -euo pipefail
cd "$(dirname "$0")/.."
export GIT_INDEX_FILE="$(mktemp -u)"
git read-tree HEAD; git add -A 2>/dev/null
# parts given by name: only those are sent, so the others do not wait for a machine
to=ios/run; [ "$*" != archive ] || to=ios/archive
if [ $# -gt 0 ] && [ $to = ios/run ]; then
  y=.github/workflows/ios.yml; keep=$(IFS='|'; echo "$*")
  blob=$(awk -v k="part: ($keep)," '!/- \{ part: / || $0 ~ k' "$y" | git hash-object -w --stdin); git update-index --cacheinfo "100644,$blob,$y"
fi
bad=$(git ls-files | grep -E '(^|/)(Admin\.txt|\.dev\.vars|.*\.jks|.*\.keystore|.*\.p8|.*\.p12)$' || true)
[ -z "$bad" ] || { echo "REFUSED, secret files in snapshot: $bad"; exit 1; }
sha=$(git commit-tree "$(git write-tree)" -p HEAD -m "ios snapshot"); rm -f "$GIT_INDEX_FILE"; unset GIT_INDEX_FILE
for try in 1 2 3 4 5 6; do git push -qf origin "$sha:refs/heads/$to" && break; [ $try = 6 ] && exit 1; sleep $((try * 10)); done; echo "sent $sha"
rm -rf .ci-ios; mkdir .ci-ios; left="${*:-unit gallery flows}" # other parts by name when the matrix in ios.yml has them
for i in $(seq 1 280); do
  sleep 15; now=""
  for p in $left; do
    git fetch -q --depth 1 origin "+refs/heads/ios-part-$p:refs/ios/$p" 2>/dev/null || { now="$now $p"; continue; }
    msg=$(git log -1 --format=%s "refs/ios/$p")
    case "$msg" in "$sha"*) mkdir ".ci-ios/$p"; git archive "refs/ios/$p" | tar -x -C ".ci-ios/$p"; echo "$p: ${msg#* }"; grep -E '"(passedTests|failedTests|failureText|testIdentifierString)"' ".ci-ios/$p/summary.json" 2>/dev/null | sort | uniq | head -12 || true;; *) now="$now $p";; esac
  done
  left=$now; [ -n "$left" ] || break
  # a run that ended leaves nothing more to wait for
  if [ $((i % 12)) = 0 ] && curl -s -m 15 "https://api.github.com/repos/Aboodsh852/waqti-thameen/actions/runs?head_sha=$sha" | grep -q '"status": "completed"'; then [ -n "${last:-}" ] && { echo "ended without: $left (GitHub may have had no machine)"; exit 1; }; last=1; fi
done
cat .ci-ios/archive/result.txt 2>/dev/null || true
grep -hE "error:" .ci-ios/*/build.txt 2>/dev/null | sed 's|.*/ios/||' | sort -u | head -40 || true
