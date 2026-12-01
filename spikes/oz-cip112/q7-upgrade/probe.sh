#!/usr/bin/env bash
# Checks which way an OpenZeppelin-based Forge can relate to the released
# canton-token-forge-0.0.1 DAR (v0.3.1): five candidate packages, each built
# against that DAR with the compiler's upgrade check and then uploaded to a
# sandbox participant that already holds it. Everything lands in .deps/q7/.
# Needs ../fetch-deps.sh run first, SDK 3.5.8, gh, curl and jq.
set -euo pipefail
export LANG=C.UTF-8

here="$(cd "$(dirname "$0")" && pwd)"
spike="$(cd "$here/.." && pwd)"
repo="$(git -C "$here" rev-parse --show-toplevel)"
deps="$spike/.deps"
work="$deps/q7"
base_tag=v0.3.1
base="$work/base/canton-token-forge-0.0.1.dar"

mkdir -p "$work/base"
[ -f "$base" ] || gh release download "$base_tag" -R "$(gh repo view --json nameWithOwner -q .nameWithOwner)" \
  -p canton-token-forge-0.0.1.dar -D "$work/base"

v1() { echo "$deps/splice/daml/dars/splice-api-token-$1-v1-1.0.0.dar"; }
oz_vendor() { echo "$deps/oz/dars/vendor/$1.dar"; }
oz_pkg() { echo "$deps/oz/packages/token/$1/.daml/dist/openzeppelin-$1-0.1.0.dar"; }

# The 0.0.1 source the release was cut from, not the working tree.
forge_src="$work/forge-src"
rm -rf "$forge_src"; mkdir -p "$forge_src"
git -C "$repo" archive "$base_tag" daml/canton-token-forge/daml | tar -x -C "$forge_src" --strip-components=2

# Splice ships metadata-v1 inside both sets; the candidates name it once.
cmp "$(v1 metadata)" "$(oz_vendor splice-api-token-metadata-v1-1.0.0)"

V1_SET=(holding metadata transfer-instruction allocation allocation-instruction allocation-request burn-mint)
OZ_SET=("$(oz_pkg token-cip112-types-v1)" "$(oz_pkg token-cip112-utils)" "$(oz_pkg token-cip112-v1)"
        "$(oz_vendor splice-api-token-holding-v2-1.0.0)"
        "$(oz_vendor splice-api-token-transfer-events-v2-1.0.0)"
        "$(oz_vendor splice-api-token-transfer-instruction-v2-1.0.0)"
        "$(oz_vendor splice-token-standard-utils-2.0.0)")

# candidate <dir> <name> <version> <upgrades: yes|no> <extra build option or ""> <data-dependency>...
candidate() {
  local dir="$work/$1" name="$2" version="$3" upgrades="$4" opt="$5"; shift 5
  mkdir -p "$dir/daml"
  # Without its own, dpm resolves the package through the spike's
  # multi-package.yaml, which does not list it.
  printf 'packages:\n  - .\n' > "$dir/multi-package.yaml"
  {
    echo "sdk-version: 3.5.8"
    echo "name: $name"
    echo "source: daml"
    echo "version: $version"
    if [ "$upgrades" = yes ]; then echo "upgrades: $base"; fi
    echo "dependencies: [daml-prim, daml-stdlib, daml-script]"
    echo "data-dependencies:"
    for d in "$@"; do echo "  - $d"; done
    echo "build-options:"
    echo "  - --target=2.1"
    if [ -n "$opt" ]; then echo "  - $opt"; fi
  } > "$dir/daml.yaml"
}

q4_modules() {
  mkdir -p "$1/daml/Forge"
  for m in Holding Instrument Preapproval Rules Transfer; do
    cp -L "$spike/q4-extras/daml/Forge/$m.daml" "$1/daml/Forge/"
  done
}

rm -rf "$work"/{a-rewrite,a-rewrite-unchecked,b-keep-and-add,c-in-place,c-in-place-flag,d-new-name,e-same-version}
V1_FORGE=(); for p in "${V1_SET[@]}"; do V1_FORGE+=("$(v1 "$p")"); done
V1_OZ=("$(v1 holding)" "$(v1 metadata)" "$(v1 transfer-instruction)")

# A: the rebuild as it would be written from scratch, under the old name.
candidate a-rewrite canton-token-forge 1.0.0 yes "" "${OZ_SET[@]}" "${V1_OZ[@]}"
q4_modules "$work/a-rewrite"
# The same package without the compiler check, so the participant judges it too.
candidate a-rewrite-unchecked canton-token-forge 1.0.0 no "" "${OZ_SET[@]}" "${V1_OZ[@]}"
q4_modules "$work/a-rewrite-unchecked"

# B: every 0.0.1 module kept as it is, the OpenZeppelin-based modules beside it.
candidate b-keep-and-add canton-token-forge 1.0.0 yes "" "${OZ_SET[@]}" "${V1_FORGE[@]}"
cp -r "$forge_src/daml/." "$work/b-keep-and-add/daml/"
q4_modules "$work/b-keep-and-add"

# C: 0.0.1's Token extended in place so OpenZeppelin's bodies run on it.
for c in c-in-place c-in-place-flag; do
  opt=""; [ "$c" = c-in-place-flag ] && opt="-Wno-template-has-new-interface-instance"
  candidate "$c" canton-token-forge 1.0.0 yes "$opt" "${OZ_SET[@]}" "${V1_FORGE[@]}"
  cp -r "$forge_src/daml/." "$work/$c/daml/"
  cp "$here/inplace/Token.daml" "$work/$c/daml/Canton/TokenForge/Token.daml"
  cp "$here/inplace/InPlaceTest.daml" "$work/$c/daml/Canton/TokenForge/"
done

# D: the rebuild under a new package name, so no upgrade relation at all.
candidate d-new-name canton-token-forge-cip112 0.1.0 no "" "${OZ_SET[@]}" "${V1_OZ[@]}"
q4_modules "$work/d-new-name"

# E: 0.0.1 unchanged, rebuilt on SDK 3.5.8 under the same name and version.
candidate e-same-version canton-token-forge 0.0.1 no "" "${V1_FORGE[@]}"
cp -r "$forge_src/daml/." "$work/e-same-version/daml/"

echo "== compiler upgrade check against $base_tag's 0.0.1"
for c in a-rewrite a-rewrite-unchecked b-keep-and-add c-in-place c-in-place-flag d-new-name e-same-version; do
  if (cd "$work/$c" && dpm build) > "$work/$c.build.log" 2>&1; then
    echo "$c: BUILT"
  else
    echo "$c: REFUSED"; grep -m3 -iE "error|upgrade" "$work/$c.build.log" | sed 's/^/    /'
  fi
done

(cd "$work/c-in-place-flag" && dpm test) > "$work/c-test.log" 2>&1 \
  && echo "c-in-place-flag: $(grep -c ': ok,' "$work/c-test.log") scenarios ok" \
  || { tail -30 "$work/c-test.log"; exit 1; }

dar() { ls "$work/$1/.daml/dist/"*.dar 2>/dev/null; }

echo "== participant upload against a sandbox that holds $base_tag's 0.0.1"
upload() {
  curl -s -o "$work/upload.out" -w '%{http_code}' -X POST \
    -H 'Content-Type: application/octet-stream' --data-binary @"$1" \
    http://localhost:7575/v2/packages
}
start_sandbox() {
  rm -f "$work/ports.json"
  (cd "$work" && dpm sandbox --dar "$base" --json-api-port 7575 --ledger-api-port 6865 \
     --canton-port-file "$work/ports.json" > "$work/sandbox.log" 2>&1 &)
  for _ in $(seq 120); do [ -s "$work/ports.json" ] && return 0; sleep 2; done
  echo "sandbox did not come up"; tail -20 "$work/sandbox.log"; exit 1
}
stop_sandbox() {
  # Anchored patterns: a bare "canton" also matches this repository's path,
  # and with it the shell running this script.
  pkill -f '^dpm sandbox' || true
  pkill -f 'canton-open-source-[0-9.]*\.jar sandbox' || true
  for _ in $(seq 30); do
    pgrep -f 'canton-open-source-[0-9.]*\.jar sandbox' > /dev/null || return 0; sleep 1
  done
}
trap stop_sandbox EXIT

# A fresh participant per candidate: an accepted 1.0.0 would otherwise become
# the neighbour the next candidate is checked against.
for c in a-rewrite-unchecked b-keep-and-add c-in-place-flag d-new-name e-same-version; do
  f="$(dar "$c")"
  start_sandbox
  code="$(upload "$f")"
  echo "$c: HTTP $code $(jq -r '.code // empty' "$work/upload.out" 2>/dev/null) $(jq -r '.cause // empty' "$work/upload.out" 2>/dev/null | head -c 300)"
  stop_sandbox
done

echo "== a Token created under 0.0.1, split by OpenZeppelin's body after the in-place upgrade"
J=http://localhost:7575
submit() {
  curl -s -X POST "$J/v2/commands/submit-and-wait-for-transaction" \
    -H 'Content-Type: application/json' -d "$1"
}
alloc() {
  curl -s -X POST "$J/v2/parties" -H 'Content-Type: application/json' \
    -d "{\"partyIdHint\":\"$1\",\"identityProviderId\":\"\"}" | jq -r .partyDetails.party
}
start_sandbox
admin="$(alloc admin)"; alice="$(alloc alice)"
token='#canton-token-forge:Canton.TokenForge.Token:Token'
created="$(submit "{\"commands\":{\"userId\":\"probe\",\"commandId\":\"create\",\"actAs\":[\"$admin\",\"$alice\"],
  \"commands\":[{\"CreateCommand\":{\"templateId\":\"$token\",\"createArguments\":{\"admin\":\"$admin\",
  \"owner\":\"$alice\",\"instrumentId\":\"FORGE\",\"amount\":\"10.0\",\"meta\":{\"values\":{}}}}}]}}" \
  | jq -r '.transaction.events[0].CreatedEvent | .templateId + " " + .contractId')"
echo "created under package ${created:0:8}"
cid="${created#* }"
echo "upload 1.0.0 (in place): HTTP $(upload "$(dar c-in-place-flag)")"
# The package-name reference resolves to the highest vetted version. Only the
# owner acts: the admin's authority comes from the 0.0.1 contract itself.
submit "{\"commands\":{\"userId\":\"probe\",\"commandId\":\"split\",\"actAs\":[\"$alice\"],
  \"commands\":[{\"ExerciseCommand\":{\"templateId\":\"$token\",\"contractId\":\"$cid\",
  \"choice\":\"Token_Split\",\"choiceArgument\":{\"amounts\":[\"4.0\",\"6.0\"]}}}]}}" \
  | jq -c '.transaction.events[] | (.CreatedEvent // .ArchivedEvent)
           | {package: .templateId[0:8], event: (if .createArgument then "created" else "archived" end),
              amount: .createArgument.amount}'
stop_sandbox
