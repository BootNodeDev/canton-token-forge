#!/usr/bin/env bash
# Fetches OpenZeppelin canton-contracts at the pinned commit and builds its
# three token packages, then sparse-fetches the Splice V1 interface DARs that
# OpenZeppelin does not vendor. Everything lands in .deps/, next to this script.
set -euo pipefail

OZ_COMMIT=d0ba6063a492d032a77d7aabd2a55b0c92cac550
SPLICE_TAG=0.8.3

here="$(cd "$(dirname "$0")" && pwd)"
deps="$here/.deps"
mkdir -p "$deps"
export LANG=C.UTF-8

if [ ! -d "$deps/oz/.git" ]; then
  git init -q "$deps/oz"
  git -C "$deps/oz" remote add origin https://github.com/OpenZeppelin/canton-contracts.git
fi
git -C "$deps/oz" fetch -q --depth 1 origin "$OZ_COMMIT"
git -C "$deps/oz" checkout -q FETCH_HEAD

for pkg in token-cip112-types-v1 token-cip112-utils token-cip112-v1; do
  (cd "$deps/oz/packages/token/$pkg" && dpm build)
done

if [ ! -d "$deps/splice/.git" ]; then
  git init -q "$deps/splice"
  git -C "$deps/splice" remote add origin https://github.com/canton-network/splice.git
  git -C "$deps/splice" config core.sparseCheckout true
  echo "daml/dars/" > "$deps/splice/.git/info/sparse-checkout"
fi
git -C "$deps/splice" fetch -q --depth 1 origin "refs/tags/$SPLICE_TAG"
git -C "$deps/splice" checkout -q FETCH_HEAD

# OpenZeppelin vendors Splice's V2 DARs from this same tag; a mismatch would
# mean the V1 DARs below and the V2 DARs they are mixed with come from different
# releases.
cmp "$deps/splice/daml/dars/splice-token-standard-utils-2.0.0.dar" \
    "$deps/oz/dars/vendor/splice-token-standard-utils-2.0.0.dar"
