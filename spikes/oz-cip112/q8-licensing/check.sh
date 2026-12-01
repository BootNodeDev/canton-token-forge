#!/usr/bin/env bash
# Collects the evidence behind the Q8 licensing answer: what licenses and
# notices OpenZeppelin and Splice ship at the pinned refs, which third-party
# packages a Forge-on-OpenZeppelin DAR and the released 0.0.1 DAR carry, and
# whether the spike prototypes copy upstream source. Read-only.
# Needs ../fetch-deps.sh and the q4-extras build first; the released DAR is the
# one ../q7-upgrade/probe.sh downloads.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
spike="$(cd "$here/.." && pwd)"
repo="$(git -C "$here" rev-parse --show-toplevel)"
oz="$spike/.deps/oz"
splice="$spike/.deps/splice"
splice_src="$spike/.deps/splice-src"

# fetch-deps.sh fetches only Splice's DARs; the copy check needs its sources.
if [ ! -d "$splice_src/.git" ]; then
  git init -q "$splice_src"
  git -C "$splice_src" remote add origin https://github.com/canton-network/splice.git
  git -C "$splice_src" config core.sparseCheckout true
  echo "token-standard/" > "$splice_src/.git/info/sparse-checkout"
  git -C "$splice_src" fetch -q --depth 1 origin refs/tags/0.8.3
  git -C "$splice_src" checkout -q FETCH_HEAD
fi

echo "== OpenZeppelin $(git -C "$oz" rev-parse --short HEAD): license files at the root"
(ls -d "$oz"/LICENSE* "$oz"/NOTICE* "$oz"/LICENSES/* 2>/dev/null || true) | sed "s|$oz/||"
head -1 "$oz/LICENSE"

echo "== OpenZeppelin token package sources by SPDX header (no header = the root MIT LICENSE)"
find "$oz/packages/token" "$oz/examples/token" -name '*.daml' -type f -not -path '*/.daml/*' | sort | while read -r f; do
  spdx="$(grep -m1 -o 'SPDX-License-Identifier: .*' "$f" | cut -d' ' -f2- || true)"
  echo "${spdx:-none}"
done | sort | uniq -c

echo "== OpenZeppelin modules derived from Splice"
grep -rl 'MIT AND Apache-2.0' --include='*.daml' "$oz/packages/token" | grep -v '/\.daml/' | sed "s|$oz/||" | sort

echo "== Splice $(git -C "$splice" rev-parse --short HEAD) (tag 0.8.3): license and notice files at the root"
git -C "$splice" ls-tree --name-only HEAD | grep -iE '^(licen|notice)' || true

list_third_party() {
  unzip -Z1 "$1" | sed -n 's|^[^/]*/\(.*\)-[0-9a-f]\{64\}\.dalf$|\1|p' \
    | grep -vE '^(daml-prim|daml-stdlib)' | grep -v "^$2" | sort
  echo "license or notice entries in the DAR: $(unzip -Z1 "$1" | grep -ciE 'licen|notice' || true)"
}

echo "== Third-party packages bundled in the q4-extras DAR (Forge on OpenZeppelin)"
list_third_party "$(ls "$spike"/q4-extras/.daml/dist/*.dar)" forge-on-oz

released="$spike/.deps/q7/base/canton-token-forge-0.0.1.dar"
if [ -f "$released" ]; then
  echo "== Third-party packages bundled in the released canton-token-forge 0.0.1 DAR"
  list_third_party "$released" canton-token-forge
fi

echo "== Forge's own license on main and on this branch"
git -C "$repo" fetch -q https://github.com/BootNodeDev/canton-token-forge.git main
echo "main: $(git -C "$repo" show FETCH_HEAD:LICENSE | head -1)"
echo "here: $(head -1 "$repo/LICENSE")"

# A line counts as copied when it is at least 45 characters after trimming,
# is not a comment or import, and appears verbatim in any upstream module.
echo "== Prototype lines found verbatim in OpenZeppelin or Splice sources (matching/total)"
norm() { sed 's/^[[:space:]]*//;s/[[:space:]]*$//' "$@" | awk 'length($0) >= 45' | grep -vE '^(--|import)' | sort -u; }
upstream="$(mktemp)"
trap 'rm -f "$upstream"' EXIT
find "$oz/packages" "$oz/examples" "$splice_src" -name '*.daml' -type f -not -path '*/.daml/*' -print0 \
  | xargs -0 cat | norm > "$upstream"
find "$spike"/q*/daml -name '*.daml' -type f -not -name '*Test*' | sort | while read -r f; do
  echo "$(norm "$f" | comm -12 - "$upstream" | wc -l | tr -d ' ')/$(wc -l < "$f" | tr -d ' ') ${f#"$spike"/}"
done
