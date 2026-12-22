given_deploy_log() {
  local service=$1
  shift
  mkdir -p "$GW_TEST_DIR/jrd/$service"
  print -l "$@" >> "$GW_TEST_DIR/jrd/$service/.gw-deploy-log"
}

test_history_lists_deploys_newest_first() {
  given_alias alpha td@alpha.local
  given_deploy_log rest-api $'1793600000\ta1b2c3d4e5f60718\tPiotr Nowak\t0' $'1793686000\tb2c3d4e5f6071829\tTest User\t3'
  given_deploy_log frontend $'1793650000\tc9d0e1f2a3b4c5d6\tTest User\t0'
  TZ=Europe/Warsaw run_gw history alpha
  assert_exit 0
  assert_contains "$gw_stdout" 'DEPLOYED          SERVICE   COMMIT     DEPLOYED BY'
  assert_contains "$gw_stdout" '2026-11-02 07:13  rest-api  a1b2c3d4   Piotr Nowak'
  assert_line_order "$gw_stdout" 'rest-api  b2c3d4e5+  Test User' 'frontend  c9d0e1f2   Test User'
  assert_line_order "$gw_stdout" 'frontend' 'rest-api  a1b2c3d4   Piotr Nowak'
}

test_history_of_one_service_with_a_limit() {
  given_alias alpha td@alpha.local
  given_deploy_log rest-api $'1793600000\ta1b2c3d4e5f60718\tPiotr Nowak\t0' $'1793686000\tb2c3d4e5f6071829\tTest User\t0'
  given_deploy_log frontend $'1793650000\tc9d0e1f2a3b4c5d6\tTest User\t0'
  run_gw history alpha rest-api -n 1
  assert_exit 0
  assert_contains "$gw_stdout" 'b2c3d4e5'
  assert_lacks "$gw_stdout" 'a1b2c3d4'
  assert_lacks "$gw_stdout" 'frontend'
}

test_history_without_deploys_says_so() {
  given_alias alpha td@alpha.local
  run_gw history alpha
  assert_exit 0
  assert_contains "$gw_stderr" 'No deploy made with gw deploy is recorded on td@alpha.local yet'
}

test_deploy_adds_to_the_history_and_keeps_the_last_50() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_repo rest-api
  given_remote_unit rest-api
  local i
  for i in {1..50}; do given_deploy_log rest-api $'1700000000\told\tSomeone\t0'; done
  run_gw deploy alpha rest-api
  assert_exit 0
  local log=$GW_TEST_DIR/jrd/rest-api/.gw-deploy-log
  assert_equals 50 "$(wc -l < "$log" | tr -d ' ')"
  assert_contains "$(tail -n 1 "$log")" "$(repo_commit rest-api)"$'\tTest User\t0'
  run_gw history alpha -n 1
  assert_contains "$gw_stdout" "rest-api  ${$(repo_commit rest-api)[1,8]}  Test User"
}

test_long_deploy_in_a_terminal_sends_a_notification() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_repo rest-api
  given_remote_unit rest-api
  GW_NOTIFY_AFTER=0 run_gw_answering '' deploy alpha rest-api
  assert_exit 0
  assert_contains "$(cat "$GW_TEST_DIR/osascript.log")" 'display notification "Deployed rest-api to td@alpha.local" with title "gw deploy"'
}

test_deploy_without_a_terminal_sends_no_notification() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_repo rest-api
  given_remote_unit rest-api
  GW_NOTIFY_AFTER=0 run_gw deploy alpha rest-api
  assert_exit 0
  assert_missing "$GW_TEST_DIR/osascript.log"
}
