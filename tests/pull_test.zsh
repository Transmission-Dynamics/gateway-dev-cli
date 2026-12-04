test_pull_installs_the_newest_test_build_by_default() {
  given_alias jerzy td@jerzy.local
  given_dld_apps
  given_remote_unit transceiver
  run_gw pull jerzy transceiver
  assert_exit 0
  assert_contains "$(updater_log)" 'TD_TEST_SYSTEM=1 MAIN_GDN_URL_ORIGIN=http://10.201.0.1:3347 apps.js update --risky td-transceiver'
  assert_contains "$gw_stderr" 'Pulled transceiver (test build)'
  assert_contains "$gw_stdout" 'build-of'
}

test_pull_at_stable_installs_prod_builds_on_a_test_gateway() {
  given_alias jerzy td@jerzy.local
  given_dld_apps http://10.201.0.1:3347
  run_gw pull jerzy rest-api@stable frontend@stable
  assert_exit 0
  assert_contains "$(updater_log)" 'TD_TEST_SYSTEM=0 MAIN_GDN_URL_ORIGIN=http://10.201.0.1:3346 apps.js update --risky --release stable td-rest-api td-frontend'
  assert_contains "$gw_stderr" 'Pulled rest-api, frontend (stable build)'
}

test_pull_mixes_channels_in_one_run() {
  given_alias alpha td@alpha.local
  given_dld_apps http://10.8.0.1:3346
  run_gw pull alpha rest-api@candidate frontend
  assert_exit 0
  assert_contains "$(updater_log)" 'TD_TEST_SYSTEM=1 MAIN_GDN_URL_ORIGIN=http://10.8.0.1:3347 apps.js update --risky td-frontend'
  assert_contains "$(updater_log)" 'TD_TEST_SYSTEM=0 MAIN_GDN_URL_ORIGIN=http://10.8.0.1:3346 apps.js update --risky --release candidate td-rest-api'
}

test_pull_records_who_pulled() {
  given_alias jerzy td@jerzy.local
  given_dld_apps
  run_gw pull jerzy rest-api
  assert_exit 0
  assert_contains "$(< "$GW_TEST_DIR/jrd/rest-api/.gw-deployed-by")" 'name=Test User'
}

test_pull_rejects_an_unknown_channel() {
  given_alias jerzy td@jerzy.local
  run_gw pull jerzy rest-api@prod
  assert_exit 2
  assert_contains "$gw_stderr" 'Unknown release channel in rest-api@prod'
  assert_missing "$GW_TEST_DIR/updater.log"
}

test_pull_shows_the_updater_output_when_it_fails() {
  given_alias jerzy td@jerzy.local
  given_dld_apps
  touch "$GW_TEST_DIR/updater-fails"
  run_gw pull jerzy rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'Error: download failed'
  assert_contains "$gw_stderr" 'Pulling rest-api failed.'
}

test_pull_asks_before_pulling_over_someone_elses_claim() {
  given_alias jerzy td@jerzy.local
  given_dld_apps
  given_claim rest-api 'Piotr Nowak' 60 'testing MTv2'
  run_gw pull jerzy rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'rest-api is claimed by Piotr Nowak'
  assert_missing "$GW_TEST_DIR/updater.log"
}
