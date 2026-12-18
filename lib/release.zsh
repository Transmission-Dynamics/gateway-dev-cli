GW_LATEST_RELEASE=${XDG_CACHE_HOME:-$HOME/.cache}/gw/latest-release

gw_watch_for_release() {
  [[ -f $GW_ROOT/VERSION && -t 2 ]] || return 0
  gw_on_exit gw_announce_release
  local -a checked_today=("$GW_LATEST_RELEASE"(Nmh-24))
  (( ${#checked_today} == 0 )) || return 0
  { mkdir -p -m 700 "${GW_LATEST_RELEASE:h}" && touch "$GW_LATEST_RELEASE" } 2> /dev/null || return 0
  setopt local_options monitor
  (
    exec {GW_STDERR_FD}>&-
    gw_fetch_latest_release || true
  ) < /dev/null > /dev/null 2>&1 &!
}

gw_fetch_latest_release() {
  local latest
  latest=$(zsh "$GW_ROOT/get.sh" --find 2> /dev/null) || return 1
  mkdir -p -m 700 "${GW_LATEST_RELEASE:h}" || return 1
  print -r -- "$latest" | gw_config_rewrite "$GW_LATEST_RELEASE"
}

gw_newer_release() {
  local current latest=''
  local -a versions
  REPLY=''
  current=$(< "$GW_ROOT/VERSION")
  [[ ! -r $GW_LATEST_RELEASE ]] || latest=$(< "$GW_LATEST_RELEASE")
  versions=("$current" "$latest")
  versions=("${(@On)versions}")
  [[ -n $latest && $latest != "$current" && ${versions[1]} == "$latest" ]] || return 1
  REPLY=$latest
}

gw_announce_release() {
  if gw_newer_release; then
    gw_hint "gw $REPLY is available, you have $(< "$GW_ROOT/VERSION"). Update with:" 'gw update'
  fi
}
