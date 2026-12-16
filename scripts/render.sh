#!/usr/bin/env bash
# Renders tools/glass/jobs.json on GitHub and brings the pictures to .render/
set -euo pipefail
cd "$(dirname "$0")/.."
export GIT_INDEX_FILE="$(mktemp -u)"
git read-tree --empty; git add -f tools/glass/*.py tools/glass/jobs.json .github/workflows/render.yml
sha=$(git commit-tree "$(git write-tree)" -m "render"); rm -f "$GIT_INDEX_FILE"; unset GIT_INDEX_FILE
git push -qf origin "$sha:refs/heads/render/run"; echo "sent $sha"
for i in $(seq 1 ${WAIT:-200}); do
  sleep 12
  git fetch -q --depth 1 origin +refs/heads/render-results:refs/render/results 2>/dev/null || continue
  msg=$(git log -1 --format=%s refs/render/results); case "$msg" in "$sha"*) break;; *) msg=;; esac
done
[ -n "${msg:-}" ] || { echo "no result yet"; exit 1; }
rm -rf .render; mkdir .render; git archive refs/render/results | tar -x -C .render
echo "$msg"; tail -n 6 .render/*.log | cut -c1-200; ls -la .render | tail -n +4 | cut -c30-
