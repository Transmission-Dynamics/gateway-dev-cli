test_trace_shows_each_ssh_call() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_remote_service rest-api a1b2c3d4e5f60718
  given_remote_unit rest-api
  GW_TRACE=1 run_gw status alpha
  assert_exit 0
  assert_contains "$gw_stderr" 'trace: ssh td@alpha.local sh -s -- < lib/remote/status.sh'
  assert_contains "$gw_stderr" 'trace: ssh td@alpha.local sh -s -- list < lib/remote/claim.sh'

  GW_TRACE=1 run_gw ssh alpha uptime
  assert_contains "$gw_stderr" 'trace: ssh td@alpha.local uptime'
}

test_trace_is_off_by_default() {
  given_alias alpha td@alpha.local
  given_remote_service rest-api a1b2c3d4e5f60718
  run_gw status alpha
  assert_lacks "$gw_stderr" 'trace:'
}

run_smoke() {
  gw_exit=0
  zsh "$GW_REPO/scripts/smoke.zsh" "$@" > "$GW_TEST_DIR/stdout" 2>&1 < /dev/null || gw_exit=$?
  gw_stdout=$(< "$GW_TEST_DIR/stdout")
  gw_stderr=''
  gw_output=$gw_stdout
}

test_smoke_runs_the_read_only_commands_against_a_gateway() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_repo rest-api
  given_remote_service rest-api a1b2c3d4e5f60718
  given_remote_unit rest-api
  given_remote_unit transceiver
  given_last_device b2b2c3c3 SBR -60 30
  run_smoke alpha
  assert_exit 0
  assert_contains "$gw_stdout" '✓ gw status alpha --all'
  assert_contains "$gw_stdout" '✓ gw devices alpha'
  assert_contains "$gw_stdout" '✓ gw logs alpha --no-follow -n 5'
  assert_contains "$gw_stdout" '✓ gw deploy alpha --dry-run rest-api'
  assert_contains "$gw_stdout" 'All passed'
  assert_lacks "$(ssh_log)" 'mark-deployed'
  assert_lacks "$(npm_log)" 'deploy'
}

test_smoke_reports_what_failed() {
  given_alias down td@unreachable.local
  run_smoke down
  assert_exit 1
  assert_contains "$gw_stdout" '✗ gw status down --all'
  assert_contains "$gw_stdout" 'skipped, no service is linked'
}
