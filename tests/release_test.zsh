given_release() {
  local version=$1 stage=$GW_TEST_DIR/stage/gw-$1
  mkdir -p "$stage" "$GW_TEST_DIR/release"
  print -r -- "$version" > "$stage/VERSION"
  print -r -- $'#!/usr/bin/env zsh\nprint -r -- "${0:A:h}" > "$GW_TEST_DIR/installed-from"' > "$stage/install.sh"
  chmod +x "$stage/install.sh"
  tar -czf "$GW_TEST_DIR/release/gw-$version.tar.gz" -C "$GW_TEST_DIR/stage" "gw-$version"
}

run_get() {
  gw_exit=0
  GW_INSTALL_DIR=$HOME/.local/share/gw zsh "$GW_REPO/get.sh" "$@" > "$GW_TEST_DIR/stdout" 2> "$GW_TEST_DIR/stderr" < /dev/null || gw_exit=$?
  gw_stderr=$(< "$GW_TEST_DIR/stderr")
}

test_get_installs_the_latest_release_and_removes_older_ones() {
  mkdir -p "$HOME/.local/share/gw/v0.0.1"
  given_release v1.2.3
  run_get
  assert_exit 0
  assert_file_equals "$GW_TEST_DIR/installed-from" "$HOME/.local/share/gw/v1.2.3"
  assert_missing "$HOME/.local/share/gw/v0.0.1"
  assert_contains "$(< "$GW_TEST_DIR/gh.log")" 'gh release view --repo Transmission-Dynamics/gateway-dev-cli'
  assert_contains "$(< "$GW_TEST_DIR/gh.log")" 'gh release download v1.2.3 --repo Transmission-Dynamics/gateway-dev-cli --pattern gw-*.tar.gz'
}

test_get_installs_the_version_asked_for() {
  given_release v1.0.0
  run_get v1.0.0
  assert_exit 0
  assert_contains "$(< "$GW_TEST_DIR/gh.log")" 'gh release download v1.0.0 --repo'
}

test_get_stops_when_that_version_is_already_installed() {
  given_release v1.2.3
  GW_CURRENT_VERSION=v1.2.3 run_get
  assert_exit 0
  assert_contains "$gw_stderr" 'gw v1.2.3 is already installed'
  assert_lacks "$(< "$GW_TEST_DIR/gh.log")" 'release download'
  assert_missing "$GW_TEST_DIR/installed-from"
}

test_get_an_unknown_version_says_so() {
  given_release v1.2.3
  run_get v9.9.9
  assert_exit 1
  assert_contains "$gw_stderr" 'Could not find v9.9.9'
}

test_get_without_a_github_login_says_how_to_sign_in() {
  GW_TEST_GH_SIGNED_OUT=1 GITHUB_TOKEN='' run_get
  assert_exit 1
  assert_contains "$gw_stderr" 'Sign in to GitHub first'
  assert_contains "$gw_stderr" 'gh auth login'
}

test_package_adds_the_version_and_leaves_out_development_files() {
  local archive listing
  archive=$(GW_DIST_DIR=$GW_TEST_DIR/dist "$GW_REPO/scripts/package.sh" v1.2.3 2> /dev/null) || fail 'package.sh failed'
  listing=$(tar -tzf "$archive")
  assert_contains "$listing" 'gw-v1.2.3/VERSION'
  assert_contains "$listing" 'gw-v1.2.3/bin/gw'
  assert_lacks "$listing" 'gw-v1.2.3/tests/'
  assert_lacks "$listing" 'gw-v1.2.3/.github/'
  assert_equals v1.2.3 "$(tar -xzOf "$archive" gw-v1.2.3/VERSION)"
}

test_package_rejects_a_version_that_is_not_a_tag() {
  GW_DIST_DIR=$GW_TEST_DIR/dist "$GW_REPO/scripts/package.sh" latest > /dev/null 2>&1 && fail 'package.sh accepted latest'
  assert_missing "$GW_TEST_DIR/dist"
}

test_installed_release_reports_its_version_and_updates_with_get() {
  local copy=$GW_TEST_DIR/installed
  mkdir -p "$copy"
  cp -R "$GW_REPO/bin" "$GW_REPO/lib" "$copy/"
  print -r -- v1.2.3 > "$copy/VERSION"
  print -r -- 'print -r -- "get $* from $GW_CURRENT_VERSION"' > "$copy/get.sh"
  assert_equals 'gw v1.2.3' "$("$copy/bin/gw" --version)"
  assert_equals 'get v2.0.0 from v1.2.3' "$("$copy/bin/gw" update v2.0.0 2> /dev/null)"
}

test_update_from_a_clone_points_to_git_pull() {
  run_gw update
  assert_exit 1
  assert_contains "$gw_stderr" 'runs from a git clone'
  assert_contains "$gw_stderr" 'pull'
}

test_readme_release_line_points_at_the_new_version() {
  local readme=$GW_TEST_DIR/README.md
  print -r -- $'# gw\n\n**Latest release:** [v0.1.0](https://example.com)\n\nmore' > "$readme"
  GW_README=$readme "$GW_REPO/scripts/set-readme-release.sh" v1.2.3 || fail 'set-readme-release.sh failed'
  assert_file_equals "$readme" $'# gw\n\n**Latest release:** [v1.2.3](https://github.com/Transmission-Dynamics/gateway-dev-cli/releases/tag/v1.2.3)\n\nmore'
}

test_readme_release_line_must_exist() {
  local readme=$GW_TEST_DIR/README.md
  print -r -- '# gw' > "$readme"
  GW_README=$readme "$GW_REPO/scripts/set-readme-release.sh" v1.2.3 > /dev/null 2>&1 && fail 'accepted a README without the line'
  assert_file_equals "$readme" '# gw'
}

test_readme_shows_a_latest_release_line() {
  grep -q '^\*\*Latest release:\*\* \[v' "$GW_REPO/README.md" || fail 'README.md has no **Latest release:** line'
}

picture_text() {
  sed -e 's/<[^>]*>/ /g' "$1" | tr -s ' '
}

test_readme_pictures_are_drawn_from_real_output() {
  local pictures=$GW_TEST_DIR/docs
  "$GW_REPO/scripts/render-readme-svgs.zsh" "$pictures" > /dev/null || fail 'render-readme-svgs.zsh failed'
  assert_contains "$(picture_text "$pictures/status.svg")" ' crash loop '
  assert_contains "$(picture_text "$pictures/status.svg")" ' 3m 05s ago '
  assert_contains "$(picture_text "$pictures/devices.svg")" ' download, upload '
  assert_contains "$(picture_text "$pictures/health.svg")" ' 78% '
  assert_contains "$(< "$pictures/health.svg")" '<rect'
  assert_lacks "$(cat "$pictures"/*.svg)" $'\e'
  local picture
  for picture in status devices health; do
    grep -q "docs/$picture.svg" "$GW_REPO/README.md" || fail "README.md does not show docs/$picture.svg"
  done
}

run_installed_gw() {
  GW_BIN=$HOME/.local/bin/gw run_gw_answering '' "$@"
}

given_latest_release_seen() {
  mkdir -p "$HOME/.cache/gw"
  print -r -- "$1" > "$HOME/.cache/gw/latest-release"
}

wait_for_latest_release() {
  local waited=0
  while [[ $(cat "$HOME/.cache/gw/latest-release" 2> /dev/null) != "$1" ]]; do
    (( waited++ < 100 )) || fail "the latest release never became $1"
    sleep 0.1
  done
}

test_an_old_gw_says_a_newer_release_is_available() {
  given_installed_release v1.9.0
  given_release v1.10.0
  run_installed_gw alias
  wait_for_latest_release v1.10.0
  run_installed_gw alias
  assert_exit 0
  assert_contains "$gw_output" 'gw v1.10.0 is available, you have v1.9.0. Update with: gw update'
  assert_equals 1 "$(grep -c 'release view' "$GW_TEST_DIR/gh.log")"
}

test_the_release_check_outlives_a_closed_terminal() {
  given_installed_release v1.0.0
  given_release v1.2.0
  GW_TEST_GH_SECONDS=1 script -q /dev/null "$HOME/.local/bin/gw" alias < /dev/null > /dev/null
  wait_for_latest_release v1.2.0
}

test_the_release_check_runs_again_after_a_day() {
  given_installed_release v1.0.0
  given_release v1.2.0
  given_latest_release_seen v1.0.0
  touch -t 202001010000 "$HOME/.cache/gw/latest-release"
  run_installed_gw alias
  wait_for_latest_release v1.2.0
}

test_a_current_gw_says_nothing_about_releases() {
  given_installed_release v1.10.0
  given_latest_release_seen v1.10.0
  run_installed_gw alias
  assert_lacks "$gw_output" 'is available'
  given_latest_release_seen v1.9.0
  run_installed_gw alias
  assert_lacks "$gw_output" 'is available'
}

test_a_failed_release_check_is_silent_and_waits_a_day() {
  given_installed_release v1.0.0
  export GW_TEST_GH_SIGNED_OUT=1 GITHUB_TOKEN=''
  run_installed_gw alias
  assert_exit 0
  assert_lacks "$gw_output" 'Sign in'
  [[ -f $HOME/.cache/gw/latest-release ]] || fail 'the check was not recorded'
}

test_scripts_are_not_told_about_releases() {
  given_installed_release v1.0.0
  given_latest_release_seen v1.2.0
  GW_BIN=$HOME/.local/bin/gw run_gw alias
  assert_lacks "$gw_stderr" 'is available'
}

test_doctor_says_whether_gw_is_the_latest_release() {
  given_installed_release v1.0.0
  : > "$(config_file aliases)"
  given_release v1.0.0
  GW_BIN=$HOME/.local/bin/gw run_gw doctor
  assert_contains "$gw_stderr" '✓ gw v1.0.0 is the latest release'
  given_release v1.2.0
  GW_BIN=$HOME/.local/bin/gw run_gw doctor
  assert_contains "$gw_stderr" '! gw v1.0.0 is out of date, the latest is v1.2.0'
  GW_TEST_GH_SIGNED_OUT=1 GITHUB_TOKEN='' GW_BIN=$HOME/.local/bin/gw run_gw doctor
  assert_contains "$gw_stderr" '! Could not check GitHub for a newer gw'
}
