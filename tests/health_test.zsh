test_health_shows_resources_as_bars() {
  given_alias alpha td@alpha.local
  given_gateway_health 78000 750000
  run_gw health alpha
  assert_exit 0
  assert_contains "$gw_stdout" 'Resources  up 21h 40m'
  assert_contains "$gw_stdout" '  CPU      ██░░░░░░░░   22%  load 0.88 on 4 CPUs'
  assert_contains "$gw_stdout" '  Memory   ██████░░░░   62%  732 MB free of 1.9 GB'
  assert_contains "$gw_stdout" '  SD card  █░░░░░░░░░    3%  27.8 GB free'
  assert_contains "$gw_stdout" '  System   ███░░░░░░░   32%  3.2 GB free'
}

test_health_colours_high_memory_and_full_disks() {
  given_alias alpha td@alpha.local
  given_gateway_health 78000 200000
  GW_TEST_SD_USED_KB=28000000 GW_COLOR=always run_gw health alpha
  assert_contains "$gw_stdout" $'\e[1m\e[31m█████████\e[0m'
  assert_contains "$gw_stdout" $'\e[1m\e[31m 90%\e[0m'
  assert_contains "$gw_stdout" $'\e[1m\e[31m 93%\e[0m'
}

test_health_rejects_extra_arguments() {
  given_alias alpha td@alpha.local
  run_gw health alpha rest-api
  assert_exit 2
  assert_contains "$gw_stderr" 'gw health takes only a gateway, not: rest-api'
}

test_health_watch_refreshes_until_stopped() {
  given_alias alpha td@alpha.local
  given_gateway_health
  run_gw_watch '^Resources ' health alpha
  (( $(grep -c '^  SD card ' "$GW_TEST_DIR/stdout") == $(grep -c '^Resources ' "$GW_TEST_DIR/stdout") )) ||
    fail 'each refresh should show each disk once'
}

test_health_watch_redraws_in_place_on_a_terminal() {
  given_alias alpha td@alpha.local
  given_gateway_health
  GW_WATCH_SECONDS=0.2 python3 "$TESTS_DIR/in_terminal.py" 3 "$GW_BIN" health alpha --watch
  local screen=$(< "$GW_TEST_DIR/terminal")
  (( ${#${(ps:\e[H:)screen}} >= 3 )) || fail 'expected at least two frames drawn from the top'
  assert_contains "$screen" $'Resources  up'
  assert_contains "$screen" $'free\e[K'
  assert_lacks "$screen" "\$'"
}

test_health_shows_tables_journal_temperature_and_clock() {
  given_alias alpha td@alpha.local
  given_gateway_health 78000 750000
  given_gateway_details
  run_gw health alpha
  assert_exit 0
  assert_contains "$gw_stdout" '  SD card  █░░░░░░░░░    3%  27.8 GB free, tables 1.1 GB'
  assert_contains "$gw_stdout" '  Journal  71 MB  kept in memory, uses RAM'
  assert_contains "$gw_stdout" '  Temp     57 °C'
  assert_contains "$gw_stdout" '  Clock    synced'
  mkdir -p "$GW_TEST_DIR/log/journal"
  run_gw health alpha
  assert_contains "$gw_stdout" '  Journal  71 MB  kept on disk'
}

test_health_warns_about_heat_and_an_unsynced_clock() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_gateway_details 81200 no
  GW_COLOR=always run_gw health alpha
  assert_contains "$gw_stdout" $'\e[1m\e[31m81 °C'
  assert_contains "$gw_stdout" 'not synced'
  assert_contains "$gw_stdout" 'NTP has not set the time'
}

test_health_leaves_out_what_the_gateway_cannot_tell() {
  given_alias alpha td@alpha.local
  given_gateway_health
  run_gw health alpha
  assert_exit 0
  assert_lacks "$gw_stdout" Journal
  assert_lacks "$gw_stdout" Temp
  assert_lacks "$gw_stdout" Clock
  assert_lacks "$gw_stdout" tables
  assert_lacks "$gw_stdout" 'Memory by service'
}

test_health_lists_memory_by_service_largest_first() {
  given_alias alpha td@alpha.local
  given_gateway_health 78000 750000
  given_remote_unit rest-api MemoryCurrent=179019776 MainPID=11
  given_remote_unit transceiver 'MemoryCurrent=[not set]' MainPID=12
  given_remote_unit mongodb MemoryCurrent=18446744073709551615 MainPID=13
  given_remote_unit db-manager ActiveState=inactive MemoryCurrent=5000000
  mkdir -p "$GW_TEST_DIR/rss"
  print -r -- 142000 > "$GW_TEST_DIR/rss/12"
  run_gw health alpha
  assert_exit 0
  assert_contains "$gw_stdout" $'Memory by service\n  rest-api      171 MB    8%\n  transceiver   139 MB    7%'
  assert_lacks "$gw_stdout" mongodb
  assert_lacks "$gw_stdout" db-manager
}
