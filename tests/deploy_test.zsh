given_deploy_setup() {
  given_alias alpha td@alpha.local
  given_repo transceiver
  given_repo rest-api
  given_repo frontend
}

test_deploy_without_services_deploys_nothing() {
  given_deploy_setup
  run_gw deploy alpha
  assert_exit 2
  assert_contains "$gw_stderr" 'No services given, nothing deployed.'
  assert_lacks "$gw_stderr" 'Gateway:'
  GW_SESSION=td@alpha.local run_gw deploy
  assert_exit 2
  assert_equals '' "$(npm_log)"
}

test_deploy_runs_only_the_listed_services_in_link_order() {
  given_deploy_setup
  run_gw deploy alpha frontend transceiver
  assert_exit 0
  assert_equals $'transceiver\trun deploy\ttd@alpha.local\nfrontend\trun deploy\ttd@alpha.local' \
    "$(npm_log | cut -f1-3)"
}

test_deploy_points_the_target_at_the_gateway_only_during_the_run() {
  given_deploy_setup
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_contains "$(npm_log)" $'rest-api\trun deploy\ttd@alpha.local'
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@original.local'
  assert_missing "$HOME/repos/rest-api/scripts/target.gw-backup"
}

test_deploy_restores_a_target_registered_under_multiple_names() {
  given_deploy_setup
  run_gw target add rest "$HOME/repos/rest-api/scripts/target"
  assert_exit 0
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@original.local'
  assert_missing "$HOME/repos/rest-api/scripts/target.gw-backup"
}

test_deploy_reports_each_step_and_ends_with_the_status_table() {
  given_deploy_setup
  given_remote_unit rest-api
  run_gw deploy alpha rest-api
  local commit=$(repo_commit rest-api)
  assert_contains "$gw_stderr" "==> Deploying rest-api main @ ${commit[1,8]} from ~/repos/rest-api to td@alpha.local"
  assert_contains "$gw_stderr" '✓ Building and deploying (npm run deploy)'
  assert_contains "$gw_stderr" "✓ Deployed rest-api @ ${commit[1,8]}"
  assert_contains "$gw_stdout" "rest-api  ${commit[1,8]}"
  assert_contains "$gw_stdout" 'Test User    running'
}

test_deploy_record_goes_stale_after_a_deploy_without_gw() {
  given_deploy_setup
  run_gw deploy alpha rest-api
  assert_contains "$gw_stdout" 'Test User'
  print -r -- 'ffffffffffffffff' > "$GW_TEST_DIR/jrd/rest-api/version"
  run_gw status alpha rest-api
  assert_contains "$gw_stdout" 'rest-api  ffffffff'
  assert_lacks "$gw_stdout" 'Test User'
}

test_deploy_failure_restores_the_target_and_summarises() {
  given_deploy_setup
  touch "$GW_TEST_DIR/npm-fails-rest-api"
  run_gw deploy alpha transceiver rest-api frontend
  assert_exit 1
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@original.local'
  assert_missing "$HOME/repos/rest-api/scripts/target.gw-backup"
  assert_contains "$gw_stderr" '✗ Building and deploying (npm run deploy) failed'
  assert_contains "$gw_stderr" '│ npm ERR! build of rest-api failed'
  assert_contains "$gw_stderr" 'Full output:'
  assert_contains "$gw_stderr" 'Deploy of rest-api failed, stopping.'
  assert_contains "$gw_stderr" 'Not started: frontend'
  assert_contains "$gw_stderr" 'Already deployed in this run: transceiver'
  assert_contains "$gw_stdout" 'transceiver'
  assert_lacks "$(npm_log)" frontend
}

test_deploy_verbose_streams_the_build_output() {
  given_deploy_setup
  run_gw deploy alpha rest-api --verbose
  assert_exit 0
  assert_contains "$gw_stderr" '> fake npm run deploy for rest-api'
}

test_deploy_warns_about_uncommitted_changes() {
  given_deploy_setup
  print -r -- 'wip' > "$HOME/repos/rest-api/wip.txt"
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_contains "$gw_stderr" '1 uncommitted changes are deployed too'
}

test_deploy_restores_a_backup_left_by_a_killed_run() {
  given_deploy_setup
  print -r -- 'td@really-original.local' > "$HOME/repos/rest-api/scripts/target.gw-backup"
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_contains "$gw_stderr" 'left over from an interrupted deploy'
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@really-original.local'
}

test_deploy_stops_before_building_when_the_gateway_is_unreachable() {
  given_deploy_setup
  run_gw deploy td@unreachable.local rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'Cannot reach td@unreachable.local over ssh.'
  assert_equals '' "$(npm_log)"
}

test_deploy_unknown_service_suggests_and_lists_linked_ones() {
  given_deploy_setup
  run_gw deploy alpha rest
  assert_exit 1
  assert_contains "$gw_stderr" 'Unknown service: rest'
  assert_contains "$gw_stderr" 'Did you mean: rest-api'
  assert_contains "$gw_stderr" 'Linked services: transceiver, rest-api, frontend'
  assert_equals '' "$(npm_log)"
}

test_deploy_misspelled_service_with_commit_is_not_taken_for_an_address() {
  given_deploy_setup
  GW_SESSION=td@alpha.local run_gw deploy rest@abc123 frontend
  assert_exit 2
  assert_contains "$gw_stderr" 'rest@abc123 looks like service@commit, but no service named rest is linked.'
  assert_contains "$gw_stderr" 'Did you mean: rest-api@abc123'
  assert_equals '' "$(npm_log)$(ssh_log)"
}

test_deploy_without_a_target_file_explains_how_to_add_one() {
  given_deploy_setup
  : > "$(config_file targets)"
  run_gw deploy alpha rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'No target file is configured inside ~/repos/rest-api'
  assert_contains "$gw_stderr" 'gw target add rest-api'
}

test_deploy_uses_the_session_gateway() {
  given_deploy_setup
  GW_SESSION=td@bravo.local run_gw deploy rest-api
  assert_exit 0
  assert_contains "$(npm_log)" $'rest-api\trun deploy\ttd@bravo.local'
}

test_deploy_pinned_commit_builds_in_a_temporary_checkout() {
  given_deploy_setup
  local pinned=$(repo_commit rest-api)
  given_second_commit rest-api
  print -r -- 'SECRET=1' > "$HOME/repos/rest-api/.env"

  run_gw deploy alpha "rest-api@${pinned[1,8]}"
  assert_exit 0
  assert_contains "$gw_stderr" '✓ [1/5] Checking out'
  assert_contains "$gw_stderr" 'Copied .env from your working copy'
  assert_contains "$gw_stderr" '✓ [3/5] Installing dependencies (npm ci)'
  assert_contains "$gw_stderr" '✓ [5/5] Removing the temporary checkout'
  assert_file_equals "$GW_TEST_DIR/jrd/rest-api/version" "$pinned"
  assert_contains "$(npm_log)" $'rest-api\tci\ttd@alpha.local'
  assert_lacks "$(npm_log | cut -f4)" "$HOME/repos/rest-api"
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@original.local'
  assert_equals "$(repo_commit rest-api)" "$(git -C "$HOME/repos/rest-api" rev-parse main)"
  assert_equals '1' "$(git -C "$HOME/repos/rest-api" worktree list | wc -l | tr -d ' ')"
  assert_equals '' "$(print -l "$TMPDIR"/gw-deploy-*(N))"
}

test_deploy_pinned_commit_in_a_session_is_not_taken_for_a_gateway() {
  given_deploy_setup
  local pinned=$(repo_commit frontend)
  GW_SESSION=td@alpha.local run_gw deploy "frontend@$pinned"
  assert_exit 0
  assert_contains "$gw_stderr" 'Gateway: td@alpha.local (session)'
}

test_deploy_pinned_failure_removes_the_temporary_checkout() {
  given_deploy_setup
  touch "$GW_TEST_DIR/npm-fails-rest-api"
  run_gw deploy alpha rest-api@HEAD
  assert_exit 1
  assert_contains "$gw_stderr" '[3/5] Installing dependencies (npm ci) failed'
  assert_equals '1' "$(git -C "$HOME/repos/rest-api" worktree list | wc -l | tr -d ' ')"
  assert_equals '' "$(print -l "$TMPDIR"/gw-deploy-*(N))"
}

test_deploy_unknown_commit_suggests_a_fetch() {
  given_deploy_setup
  run_gw deploy alpha rest-api@deadbeef
  assert_exit 1
  assert_contains "$gw_stderr" 'deadbeef is not a commit or tag in ~/repos/rest-api.'
  assert_contains "$gw_stderr" 'git -C ~/repos/rest-api fetch --tags'
}

test_deploy_dry_run_shows_the_plan_and_changes_nothing() {
  given_deploy_setup
  local head=$(repo_commit rest-api)
  given_remote_service rest-api "$head"
  given_remote_service frontend 1111111122222222
  print -r -- 'wip' > "$HOME/repos/frontend/wip.txt"
  git -C "$HOME/repos/transceiver" tag v1.0.0

  run_gw deploy alpha --dry-run rest-api frontend transceiver@v1.0.0
  assert_exit 0
  assert_contains "$gw_stderr" 'Dry run, nothing is changed'
  assert_contains "$gw_stdout" "transceiver  v1.0.0  ${$(repo_commit transceiver)[1,8]}  -             temporary checkout"
  assert_contains "$gw_stdout" "rest-api     main    ${head[1,8]}  ${head[1,8]}      clean"
  assert_contains "$gw_stdout" "11111111      1 uncommitted"
  assert_equals '' "$(npm_log)"
  assert_file_equals "$GW_TEST_DIR/jrd/rest-api/version" "$head"
  assert_missing "$GW_TEST_DIR/jrd/rest-api/.gw-deployed-by"
}

test_deploy_dry_run_against_an_unreachable_gateway_still_prints_the_plan() {
  given_deploy_setup
  run_gw deploy td@unreachable.local -n rest-api
  assert_exit 1
  assert_contains "$gw_stdout" 'rest-api  main'
  assert_contains "$gw_stdout" '?'
}

test_deploy_unknown_option_is_rejected() {
  given_deploy_setup
  run_gw deploy alpha frontend --74695ef8
  assert_exit 2
  assert_contains "$gw_stderr" 'Unknown option for gw deploy: --74695ef8'
  assert_equals '' "$(npm_log)"
}

test_deploy_interrupted_restores_the_target_and_exits_130() {
  given_deploy_setup
  touch "$GW_TEST_DIR/npm-pause"
  "$GW_BIN" deploy alpha rest-api frontend > "$GW_TEST_DIR/stdout" 2> "$GW_TEST_DIR/stderr" < /dev/null &
  local gw_pid=$! waited=0
  while [[ ! -f $GW_TEST_DIR/npm-paused ]] && (( waited < 100 )); do
    sleep 0.1
    waited=$(( waited + 1 ))
  done
  [[ -f $GW_TEST_DIR/npm-paused ]] || fail 'npm never started'
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@alpha.local'

  kill -TERM $gw_pid
  rm "$GW_TEST_DIR/npm-pause"
  gw_exit=0
  wait $gw_pid || gw_exit=$?
  gw_stderr=$(< "$GW_TEST_DIR/stderr")
  assert_exit 130
  assert_contains "$gw_stderr" 'Interrupted'
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@original.local'
  assert_missing "$HOME/repos/rest-api/scripts/target.gw-backup"
  assert_lacks "$(npm_log)" frontend
}

test_deploy_refuses_while_another_deploy_of_the_repo_runs() {
  given_deploy_setup
  local lock=$HOME/.cache/gw/deploys/${${HOME}//\//%}%repos%rest-api runner
  mkdir -p "$lock"
  sleep 30 &
  runner=$!
  print -r -- $runner > "$lock/pid"
  run_gw deploy alpha rest-api
  kill $runner 2> /dev/null || true
  assert_exit 1
  assert_contains "$gw_stderr" "Another gw deploy of rest-api is running (pid $runner)"
  assert_file_equals "$HOME/repos/rest-api/scripts/target" 'td@original.local'
  assert_lacks "$(npm_log 2> /dev/null || true)" 'run deploy'
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_missing "$lock"
}

test_deploy_with_uncommitted_changes_shows_a_plus_in_status() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_repo rest-api
  given_remote_unit rest-api
  print -r -- 'work in progress' > "$HOME/repos/rest-api/wip.txt"
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_contains "$gw_stderr" "gw status shows ${$(repo_commit rest-api)[1,8]}+"
  assert_contains "$(cat "$GW_TEST_DIR/jrd/rest-api/.gw-deployed-by")" 'dirty=1'
  run_gw status alpha
  assert_contains "$gw_stdout" "rest-api  ${$(repo_commit rest-api)[1,8]}+"
}

test_clean_deploy_shows_no_plus_in_status() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_repo rest-api
  given_remote_unit rest-api
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_contains "$(cat "$GW_TEST_DIR/jrd/rest-api/.gw-deployed-by")" 'dirty=0'
  run_gw status alpha
  assert_contains "$gw_stdout" "rest-api  ${$(repo_commit rest-api)[1,8]} "
}

test_status_verbose_explains_the_plus() {
  given_alias alpha td@alpha.local
  given_remote_service rest-api a1b2c3d4e5f60718
  run_gw status alpha --verbose
  assert_contains "$gw_stdout" 'COMMIT+  deployed with uncommitted changes on top of that commit'
}

test_deploy_records_the_commit_when_the_deploy_script_copies_no_version() {
  local app=$GW_TEST_DIR/jrd/rest-api commit
  given_alias alpha td@alpha.local
  given_repo rest-api
  given_remote_service rest-api 763c6293 202606191131
  given_remote_unit rest-api
  touch "$GW_TEST_DIR/npm-copies-no-version"
  commit=$(repo_commit rest-api)
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_file_equals "$app/version" "$commit"
  assert_contains "$(< "$app/.gw-deployed-by")" "commit=$commit"
  assert_contains "$(< "$app/.gw-deploy-log")" "$commit"
  assert_contains "$gw_stdout" "${commit[1,8]}"
  assert_lacks "$gw_stdout" '2026-06-19'
}

test_deploy_keeps_the_version_the_deploy_script_shipped() {
  given_alias alpha td@alpha.local
  given_repo rest-api
  given_remote_unit rest-api
  print -r -- '-dirty' > "$GW_TEST_DIR/npm-version-suffix"
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_file_equals "$GW_TEST_DIR/jrd/rest-api/version" "$(repo_commit rest-api)-dirty"
}

test_deploy_builds_with_the_node_from_nvmrc() {
  given_deploy_setup
  given_nvm_node 22.23.5
  print -r -- 22.23.5 > "$HOME/repos/rest-api/.nvmrc"
  run_gw deploy alpha rest-api transceiver
  assert_exit 0
  assert_contains "$gw_stderr" '✓ Building and deploying with Node v22.23.5 (npm run deploy)'
  assert_contains "$(< "$GW_TEST_DIR/node.log")" $'rest-api\t'"$NVM_DIR/versions/node/v22.23.5/bin/node"
  assert_lacks "$(grep '^transceiver' "$GW_TEST_DIR/node.log")" v22.23.5
}

test_deploy_stops_when_the_nvmrc_node_is_not_installed() {
  given_deploy_setup
  given_nvm_node 22.23.5
  print -r -- 99 > "$HOME/repos/rest-api/.nvmrc"
  run_gw deploy alpha rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'rest-api needs Node 99 from .nvmrc in ~/repos/rest-api, and nvm does not have it.'
  assert_contains "$gw_stderr" 'nvm install 99'
  assert_equals '' "$(npm_log)"
}

test_deploy_without_nvm_warns_and_uses_the_node_on_path() {
  given_deploy_setup
  print -r -- 22.23.5 > "$HOME/repos/rest-api/.nvmrc"
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_contains "$gw_stderr" 'rest-api asks for Node 22.23.5 in .nvmrc, but nvm is not installed'
  assert_contains "$(npm_log)" $'rest-api\trun deploy'
}

test_deploy_pinned_commit_uses_the_nvmrc_of_that_commit() {
  given_deploy_setup
  given_nvm_node 20.1.0
  print -r -- 20.1.0 > "$HOME/repos/rest-api/.nvmrc"
  git -C "$HOME/repos/rest-api" add .nvmrc
  git -C "$HOME/repos/rest-api" commit --quiet --message 'Pin node'
  print -r -- 99 > "$HOME/repos/rest-api/.nvmrc"
  run_gw deploy alpha "rest-api@$(repo_commit rest-api)"
  assert_exit 0
  assert_contains "$gw_stderr" 'Building and deploying with Node v20.1.0'
}

test_deploy_follow_restarts_services_that_did_not_restart_then_shows_logs() {
  given_deploy_setup
  given_remote_unit rest-api StartedAgo=0
  given_remote_unit transceiver StartedAgo=3600
  run_gw deploy alpha rest-api transceiver frontend --follow
  assert_exit 0
  assert_equals 'td-transceiver.service' "$(< "$GW_TEST_DIR/restarts.log")"
  assert_contains "$gw_stderr" 'Restarted transceiver'
  assert_contains "$(ssh_log | tail -n 1)" 'journalctl -u td-transceiver.service -u td-rest-api.service --since=-5s -f'
  assert_lacks "$(ssh_log | tail -n 1)" frontend
}

test_deploy_follow_does_nothing_on_a_dry_run() {
  given_deploy_setup
  given_remote_unit rest-api StartedAgo=3600
  run_gw deploy alpha rest-api --follow --dry-run
  assert_exit 0
  assert_missing "$GW_TEST_DIR/restarts.log"
  assert_equals '' "$(npm_log)"
}
