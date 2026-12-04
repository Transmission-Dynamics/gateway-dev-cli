#!/usr/bin/env zsh
# Runs every read-only gw command against a real gateway; run it before tagging a release
emulate -R zsh
setopt no_unset pipe_fail

gateway=${1:-}
[[ -n $gateway ]] || { print -u2 -r -- 'Usage: scripts/smoke.zsh <gateway>'; exit 2; }

gw=${0:A:h:h}/bin/gw
repos=${XDG_CONFIG_HOME:-$HOME/.config}/gw/repos
services=($(awk 'NF && $1 !~ /^#/ { print $1 }' "$repos" 2> /dev/null))
log=$(mktemp "${${TMPDIR:-/tmp}%/}/gw-smoke.XXXXXX")
failed=()

check() {
  local exit_code=0
  print -r -- "\$ gw $*" >> "$log"
  "$gw" "$@" < /dev/null >> "$log" 2>&1 || exit_code=$?
  if (( exit_code == 0 )); then
    print -r -- "✓ gw $*"
  else
    print -r -- "✗ gw $* (exit $exit_code)"
    failed+=("gw $*")
  fi
}

check status "$gateway" --all
check devices "$gateway"
check health "$gateway"
check submodules "$gateway"
check logs "$gateway" --no-follow -n 5
if (( ${#services} > 0 )); then
  check deploy "$gateway" --dry-run "${services[@]}"
else
  print -r -- '- gw deploy --dry-run skipped, no service is linked'
fi

print -r -- "Output: $log"
if (( ${#failed} > 0 )); then
  print -r -- "${#failed} failed: ${(j:, :)failed}"
  exit 1
fi
print -r -- 'All passed'
