#!/usr/bin/env bash
# Checks whether dpm's git-hosted DAR dependencies can replace
# scripts/fetch-dep.sh. Each case copies a package into .deps/q9/, rewrites its
# data-dependencies as git: lines, and asserts the outcome: a byte-identical
# DAR, a passing suite, or a specific refusal.
# Needs ../fetch-deps.sh and the repo's `npm run setup` run first, SDK 3.4.11
# and 3.5.8 installed, and network. Git dependencies need dpm 1.1.0 or later
# while the 3.5.8 SDK bundles 1.0.21, so the script downloads dpm 1.1.3 from
# its GitHub release and runs every case with that binary. The git cache it
# fills is dpm's own, under ~/.dpm/cache/git.
set -euo pipefail
export LANG=C.UTF-8

here="$(cd "$(dirname "$0")" && pwd)"
spike="$(cd "$here/.." && pwd)"
repo="$(git -C "$here" rev-parse --show-toplevel)"
work="$spike/.deps/q9"
mkdir -p "$work"

DPM_VERSION=1.1.3
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)  plat=linux-amd64;  sum=a0fee4ca05ad239d30fba2636b8857554f8046e0840a7d9369f547d9eb1a937c ;;
  Linux-aarch64) plat=linux-arm64;  sum=b22e77f02da7b8c72614095885e17d2fbcd4376f3d76d93b84f7fb4657a1346a ;;
  Darwin-arm64)  plat=darwin-arm64; sum=fb6954ea226b81ce1f8f0af68bd110a0771fdf4cb9f522a9dcb33ad108807773 ;;
  Darwin-x86_64) plat=darwin-amd64; sum=ca5e4d49324bb75d9ad8ac5149845e140840c83e443c85e1ca236b1c8d032cb3 ;;
  *) echo "no dpm $DPM_VERSION digest recorded for $(uname -s)-$(uname -m)" >&2; exit 1 ;;
esac
dpm="$work/dpm-$DPM_VERSION/dpm"
if [ ! -x "$dpm" ]; then
  tarball="dpm-$DPM_VERSION-$plat.tar.gz"
  mkdir -p "$work/dpm-$DPM_VERSION"
  curl -fsSL "https://github.com/digital-asset/dpm/releases/download/$DPM_VERSION/$tarball" -o "$work/$tarball"
  echo "$sum  $work/$tarball" | sha256sum -c - >/dev/null
  tar xzf "$work/$tarball" -C "$work/dpm-$DPM_VERSION"
fi

SPLICE_067=c8d8d977794c514ed2ee9eb64de322a6779898f3
SPLICE_083=8460154135f39019b8bb370c9c1321ff13c9bb10
FORGE_RELEASE=v0.3.1
FORGE_RELEASE_SHA256=147835e775e523f78c784996c43500c57e1ed97bcab97c97df6515b65f9332da

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

# expect_refusal <label> <pattern> <command...>: the command must fail and its
# output must match the pattern, so an unrelated failure cannot pass the case.
expect_refusal() {
  local label="$1" pattern="$2" out; shift 2
  if out="$("$@" 2>&1)"; then fail "$label: expected a refusal, got success"; fi
  grep -q -- "$pattern" <<<"$out" || { echo "$out" >&2; fail "$label: refused, but not with '$pattern'"; }
  pass "$label"
}

# Rewrites the stable-name symlink lines fetch-dep.sh serves into git: lines
# for one Splice ref.
gitify() {
  local yaml="$1" ref="$2"
  sed -i.bak -E "s#\.\./\.\./deps/splice-daml/dars/(splice-api-token-[a-z-]+-v1)\.dar#git:github.com/canton-network/splice\#$ref?path=daml/dars/\1-1.0.0.dar#" "$yaml"
  rm -f "$yaml.bak"
  grep -q "deps/" "$yaml" && fail "$yaml still names deps/"
  return 0
}

set_sdk() { sed -i.bak "s/^sdk-version: .*/sdk-version: $2/" "$1"; rm -f "$1.bak"; }

# The repo's Daml tree, with the root multi-package.yaml so `dpm install` at
# the root covers both packages.
fresh_tree() {
  local dir="$work/$1"
  rm -rf "$dir"; mkdir -p "$dir/daml"
  cp -R "$repo/daml/canton-token-forge" "$repo/daml/canton-token-forge-test" "$dir/daml/"
  cp "$repo/multi-package.yaml" "$dir/"
  rm -rf "$dir"/daml/*/.daml
  echo "$dir"
}

forge_dar() { echo "$1/daml/canton-token-forge/.daml/dist/canton-token-forge-0.0.1.dar"; }

echo "== 1. Forge on SDK 3.5.8: vendored paths vs git: lines at tag 0.6.7"
vendored="$(fresh_tree vendored)"
set_sdk "$vendored/daml/canton-token-forge/daml.yaml" 3.5.8
sed -i.bak "s#\.\./\.\./deps#$repo/deps#" "$vendored/daml/canton-token-forge/daml.yaml"
(cd "$vendored/daml/canton-token-forge" && "$dpm" build >/dev/null)
git358="$(fresh_tree git358)"
for y in "$git358"/daml/*/daml.yaml; do set_sdk "$y" 3.5.8; gitify "$y" 0.6.7; done
expect_refusal "1a. build before install is refused" "DAR_NOT_INSTALLED" \
  bash -c "cd '$git358/daml/canton-token-forge' && '$dpm' build"
expect_refusal "1b. update --check refuses an unpinned tag" "has no commit pin" \
  bash -c "cd '$git358' && '$dpm' update --check"
(cd "$git358" && "$dpm" install >/dev/null)
[ "$(grep -c "splice#$SPLICE_067?" "$git358/daml/canton-token-forge/daml.yaml")" = 7 ] \
  || fail "1c. root install did not pin the production package to $SPLICE_067"
[ "$(grep -c "splice#$SPLICE_067?" "$git358/daml/canton-token-forge-test/daml.yaml")" = 7 ] \
  || fail "1c. root install did not pin the test package to $SPLICE_067"
pass "1c. one root install pins every line of both packages to $SPLICE_067"
(cd "$git358" && "$dpm" update --check >/dev/null) || fail "1d. update --check after install"
pass "1d. update --check passes once pinned"
(cd "$git358/daml/canton-token-forge" && "$dpm" build >/dev/null)
cmp -s "$(forge_dar "$vendored")" "$(forge_dar "$git358")" \
  || fail "1e. git-dependency DAR differs from the vendored one"
pass "1e. byte-identical DAR ($(sha256sum "$(forge_dar "$git358")" | cut -c1-16)...)"
results="$(cd "$git358/daml/canton-token-forge-test" && "$dpm" test 2>&1 || true)"
ok="$(grep -c ': ok,' <<<"$results" || true)"
bad="$(grep -E -c ': (failed|FAILED)' <<<"$results" || true)"
[ "$bad" = 0 ] && [ "$ok" -gt 0 ] || { echo "$results" | tail -20 >&2; fail "1f. suite: $ok ok, $bad failed"; }
pass "1f. integration suite on git deps: $ok ok, 0 failed"

echo "== 2. the same pinned lines on SDK 3.4.11"
git34="$(fresh_tree git34)"
gitify "$git34/daml/canton-token-forge/daml.yaml" "$SPLICE_067"
expect_refusal "2. damlc 3.4.11 reads the git: line as a file path" "openBinaryFile: does not exist" \
  bash -c "cd '$git34/daml/canton-token-forge' && '$dpm' install >/dev/null && '$dpm' build"

echo "== 3. structured mapping on SDK 3.5.8"
mapped="$work/mapped"
rm -rf "$mapped"; cp -R "$git358/daml/canton-token-forge" "$mapped"; rm -rf "$mapped/.daml"
printf 'packages:\n  - .\n' > "$mapped/multi-package.yaml"
sed -i.bak -E "s#^  - \"?git:github.com/canton-network/splice\#([0-9a-f]+)\?path=([^\"]+)\"?#  - git:\n      url: github.com/canton-network/splice\n      ref: \1\n      path: \2#" "$mapped/daml.yaml"
grep -q "^      url: github.com/canton-network/splice" "$mapped/daml.yaml" || fail "3. mapping rewrite did not apply"
expect_refusal "3. structured mapping needs SDK 3.6" "only supported on SDK 3.6 and later" \
  bash -c "cd '$mapped' && '$dpm' build"

echo "== 4. the Q1 prototype with every Splice DAR from the 0.8.3 tag through an @alias"
q1="$work/q1-alias"
rm -rf "$q1"; cp -R "$spike/q1-holding" "$q1"; rm -rf "$q1/.daml"
printf 'packages:\n  - .\n' > "$q1/multi-package.yaml"
oz="$spike/.deps/oz/packages/token"
cat > "$q1/daml.yaml" <<EOF
sdk-version: 3.5.8
name: forge-on-oz-q1
source: daml
version: 0.0.1
artifact-locations:
  "@splice":
    url: git:github.com/canton-network/splice
dependencies:
  - daml-prim
  - daml-stdlib
  - daml-script
data-dependencies:
  - $oz/token-cip112-types-v1/.daml/dist/openzeppelin-token-cip112-types-v1-0.1.0.dar
  - $oz/token-cip112-utils/.daml/dist/openzeppelin-token-cip112-utils-0.1.0.dar
  - $oz/token-cip112-v1/.daml/dist/openzeppelin-token-cip112-v1-0.1.0.dar
  - "@splice#0.8.3?path=daml/dars/splice-api-token-metadata-v1-1.0.0.dar"
  - "@splice#0.8.3?path=daml/dars/splice-api-token-holding-v2-1.0.0.dar"
  - "@splice#0.8.3?path=daml/dars/splice-api-token-transfer-events-v2-1.0.0.dar"
  - "@splice#0.8.3?path=daml/dars/splice-token-standard-utils-2.0.0.dar"
  - "@splice#0.8.3?path=daml/dars/splice-api-token-holding-v1-1.0.0.dar"
build-options:
  - --target=2.1
EOF
(cd "$q1" && "$dpm" install >/dev/null)
grep -q '"@splice#' "$q1/daml.yaml" && fail "4a. install left an @alias line in place"
[ "$(grep -c "splice#$SPLICE_083?" "$q1/daml.yaml")" = 5 ] || fail "4a. alias lines not pinned to $SPLICE_083"
pass "4a. install expands every @splice line into a full git: line pinned to $SPLICE_083"
results="$(cd "$q1" && "$dpm" test 2>&1 || true)"
ok="$(grep -c ': ok,' <<<"$results" || true)"
[ "$ok" = 4 ] || { echo "$results" | tail -20 >&2; fail "4b. Q1 tests: $ok of 4 ok"; }
pass "4b. Q1 tests on Splice 0.8.3 git deps: 4 ok"

echo "== 5. a consumer taking Forge's DAR as a GitHub release asset"
asset_line="git:github.com/BootNodeDev/canton-token-forge?release=$FORGE_RELEASE\&asset=canton-token-forge-0.0.1.dar"
consumer() {
  local dir="$work/$1"
  rm -rf "$dir"; cp -R "$repo/consumer-smoke/consumer" "$dir"; rm -rf "$dir/.daml" "$dir/vendor"
  printf 'packages:\n  - .\n' > "$dir/multi-package.yaml"
  set_sdk "$dir/daml.yaml" "$2"
  sed -i.bak "s#^  - vendor/canton-token-forge.dar#  - $asset_line#" "$dir/daml.yaml"
  grep -q "release=$FORGE_RELEASE" "$dir/daml.yaml" || fail "5. release line rewrite did not apply"
  (cd "$dir" && "$dpm" install >/dev/null)
  echo "$dir"
}
c358="$(consumer consumer358 3.5.8)"
grep -q "#" <(grep "canton-token-forge?" "$c358/daml.yaml") && fail "5a. a release line was pinned to a commit"
pass "5a. install leaves the release line unpinned: $(grep -o 'git:[^ ]*' "$c358/daml.yaml")"
(cd "$c358" && "$dpm" build >/dev/null) || fail "5b. consumer on 3.5.8 does not build"
fetched="$(find ~/.dpm/cache/git/github.com/BootNodeDev/canton-token-forge -name canton-token-forge-0.0.1.dar | head -1)"
[ "$(sha256sum "$fetched" | cut -d' ' -f1)" = "$FORGE_RELEASE_SHA256" ] || fail "5b. fetched asset digest differs"
pass "5b. consumer on 3.5.8 builds against the $FORGE_RELEASE asset, digest as published"
c34="$(consumer consumer34 3.4.11)"
expect_refusal "5c. the same consumer on SDK 3.4.11 does not build" "damlc:" \
  bash -c "cd '$c34' && '$dpm' build"

echo "All cases passed."
