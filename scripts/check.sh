#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/common.sh"
bin=${1:-$ROOT/target/bin}
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
bad=0
for p in $PROGRAMS; do
  if ! "$bin/$p-c-O2" > "$scratch/want"; then
    echo "$p c-O2: failed to run baseline" >&2
    bad=1
    continue
  fi
  for v in $VARIANTS; do
    [ "$v" != c-O2 ] && selected "$v" || continue
    if [ "$v" = kizu-direct ] && [ "$KIZU_DIRECT" = 0 ]; then
      continue
    fi
    if ! "$bin/$p-$v" > "$scratch/got"; then
      echo "$p $v: failed to run" >&2
      bad=1
    elif ! cmp -s "$scratch/want" "$scratch/got"; then
      echo "$p $v: got '$(cat "$scratch/got")', want '$(cat "$scratch/want")'" >&2
      bad=1
    fi
  done
  echo "$p: $(cat "$scratch/want")"
done
exit $bad
