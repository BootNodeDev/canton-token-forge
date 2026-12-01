#!/usr/bin/env bash
# Moves a throwaway copy of the repo to SDK 3.5.8 and Splice 0.8.3, then runs
# the production build, the Daml suite and the consumer smoke test on it, and
# finally compiles a consumer still on SDK 3.4.11 against the 3.5.8 DAR.
# Nothing outside .deps/q6/ is touched. Needs SDKs 3.4.11 and 3.5.8 installed.
set -euo pipefail
export LANG=C.UTF-8

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(git -C "$here" rev-parse --show-toplevel)"
work="$here/../.deps/q6"
rm -rf "$work"
mkdir -p "$work/repo"

git -C "$repo" archive HEAD | tar -x -C "$work/repo"
cd "$work/repo"
sed -i 's/^SPLICE_TAG=.*/SPLICE_TAG=0.8.3/' versions.env
sed -i 's/^sdk-version: 3\.4\.11$/sdk-version: 3.5.8/' \
  daml/canton-token-forge/daml.yaml \
  daml/canton-token-forge-test/daml.yaml \
  consumer-smoke/consumer/daml.yaml
grep -H '^sdk-version:' daml/*/daml.yaml consumer-smoke/consumer/daml.yaml

bash scripts/fetch-dep.sh >/dev/null

# The V1 interface packages are the only Splice inputs of the production DAR.
# If the repo has its own 0.6.7 vendor, show whether the move changed them.
if [ -d "$repo/deps/splice-daml/dars" ]; then
  for p in holding metadata transfer-instruction allocation allocation-instruction \
           allocation-request burn-mint; do
    f="splice-api-token-$p-v1.dar"
    if cmp -s "$repo/deps/splice-daml/dars/$f" "deps/splice-daml/dars/$f"; then
      echo "same bytes at 0.6.7 and 0.8.3: $f"
    else
      echo "CHANGED between 0.6.7 and 0.8.3: $f"
    fi
  done
fi

(cd daml/canton-token-forge && dpm build)
(cd daml/canton-token-forge-test && dpm test) > "$work/test.log" 2>&1 || {
  tail -40 "$work/test.log"; exit 1; }
echo "Daml suite: $(grep -c ': ok,' "$work/test.log") scenarios ok"
bash scripts/consumer-smoke.sh

# A downstream repository that has not moved off 3.4.11 yet.
cp -r "$repo/consumer-smoke/consumer" "$work/old-consumer"
rm -rf "$work/old-consumer/.daml" "$work/old-consumer/vendor"
mkdir "$work/old-consumer/vendor"
cp daml/canton-token-forge/.daml/dist/canton-token-forge-0.0.1.dar \
   "$work/old-consumer/vendor/canton-token-forge.dar"
# Without its own, dpm resolves this package through the spike's
# multi-package.yaml, which does not list it, and refuses to build.
printf 'packages:\n  - .\n' > "$work/old-consumer/multi-package.yaml"
(cd "$work/old-consumer" && grep '^sdk-version:' daml.yaml && dpm build)
echo "SDK 3.4.11 consumer compiled against the SDK 3.5.8 DAR"
