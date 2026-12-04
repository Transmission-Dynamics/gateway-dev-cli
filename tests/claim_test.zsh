given_claim_setup() {
  given_alias alpha td@alpha.local
  given_gateway_health
  given_remote_service rest-api a1b2c3d4e5f60718
  given_remote_service frontend c9d0e1f2a3b4c5d6
  given_remote_service transceiver e5f6a7b8c9d00112
}

test_claim_without_services_claims_every_deployed_one() {
  given_claim_setup
  run_gw claim alpha -m 'testing MTv2'
  assert_exit 0
  assert_contains "$gw_stderr" 'Claimed frontend, rest-api, transceiver on td@alpha.local'
  assert_contains "$(claim_file rest-api)" 'name=Test User'
  assert_contains "$(claim_file transceiver)" 'message=testing MTv2'
}

test_claim_with_services_claims_only_those() {
  given_claim_setup
  run_gw claim alpha rest-api frontend
  assert_exit 0
  assert_contains "$gw_stderr" 'Claimed rest-api, frontend on td@alpha.local'
  assert_equals '' "$(claim_file transceiver)"
}

test_claim_of_a_service_not_deployed_fails_and_claims_the_rest() {
  given_claim_setup
  run_gw claim alpha rest-api nothing-here
  assert_exit 1
  assert_contains "$gw_stderr" 'Nothing is deployed for nothing-here on this gateway'
  assert_contains "$gw_stderr" 'Claimed rest-api'
}

test_claim_of_others_needs_yes_without_a_terminal() {
  given_claim_setup
  given_claim rest-api 'Piotr Nowak' 7300 'testing MTv2'
  run_gw claim alpha rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'rest-api is claimed by Piotr Nowak 2h 01m ago: testing MTv2'
  assert_contains "$gw_stderr" 'gw claim alpha rest-api --yes'
  assert_contains "$(claim_file rest-api)" 'name=Piotr Nowak'
  run_gw claim alpha rest-api --yes
  assert_exit 0
  assert_contains "$(claim_file rest-api)" 'name=Test User'
}

test_claim_asks_before_taking_over_and_for_a_message() {
  given_claim_setup
  given_claim rest-api 'Piotr Nowak' 60
  run_gw_answering $'n\n' claim alpha rest-api
  assert_exit 1
  assert_contains "$gw_output" 'Take it over? [y/N]'
  assert_contains "$(claim_file rest-api)" 'name=Piotr Nowak'
  run_gw_answering $'y\nfixing tasks\n' claim alpha rest-api
  assert_exit 0
  assert_contains "$gw_output" 'Message (Enter to skip):'
  assert_contains "$(claim_file rest-api)" 'message=fixing tasks'
}

test_claim_release_removes_only_your_claims() {
  given_claim_setup
  given_claim rest-api 'Test User' 60
  given_claim frontend 'Piotr Nowak' 60
  run_gw claim alpha --release
  assert_exit 0
  assert_contains "$gw_stderr" 'Released rest-api'
  assert_contains "$gw_stderr" 'frontend is claimed by Piotr Nowak, not you, so it stays claimed'
  assert_equals '' "$(claim_file rest-api)"
  assert_contains "$(claim_file frontend)" 'name=Piotr Nowak'
  run_gw claim alpha --release
  assert_lacks "$gw_stderr" 'Released'
}

test_claims_show_on_status_health_and_devices() {
  given_claim_setup
  given_remote_unit rest-api
  given_claim rest-api 'Piotr Nowak' 7300 'testing MTv2'
  given_claim frontend 'Piotr Nowak' 7300 'testing MTv2'
  given_claim transceiver 'Test User' 60
  given_last_device a1a1a1a1a1a1 SBR -50 10
  local command
  for command in status health devices; do
    run_gw "$command" alpha
    assert_exit 0
    assert_contains "$gw_stderr" 'Piotr Nowak claimed frontend, rest-api 2h 01m ago: testing MTv2'
    assert_contains "$gw_stderr" 'You claimed transceiver'
  done
  run_gw status alpha transceiver
  assert_lacks "$gw_stderr" 'Piotr Nowak'
}

test_deploy_over_others_needs_yes_without_a_terminal() {
  given_claim_setup
  given_repo rest-api
  given_deployed_by rest-api 'Piotr Nowak'
  run_gw deploy alpha rest-api
  assert_exit 1
  assert_contains "$gw_stderr" 'rest-api was deployed by Piotr Nowak on 2026-11-02 10:13 (a1b2c3d4)'
  assert_contains "$gw_stderr" 'gw deploy alpha rest-api --yes'
  assert_equals '' "$(npm_log)"
  run_gw deploy alpha rest-api --yes
  assert_exit 0
  assert_contains "$(npm_log)" 'rest-api'
  assert_equals '' "$(claim_file rest-api)"
}

test_deploy_of_your_own_unclaimed_services_asks_nothing() {
  given_claim_setup
  given_repo rest-api
  given_deployed_by rest-api 'Test User'
  given_claim rest-api 'Test User' 60
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_lacks "$gw_stderr" 'claimed by'
}

test_deploy_asks_to_override_then_to_claim() {
  given_claim_setup
  given_repo rest-api
  given_repo transceiver
  given_claim transceiver 'Piotr Nowak' 60 'testing MTv2'
  run_gw_answering $'n\n' deploy alpha rest-api transceiver
  assert_exit 1
  assert_contains "$gw_output" 'transceiver is claimed by Piotr Nowak'
  assert_contains "$gw_output" 'Deploy over it? [y/N]'
  assert_equals '' "$(npm_log)"
  run_gw_answering $'y\n\nmy fix\n' deploy alpha rest-api transceiver
  assert_exit 0
  assert_contains "$gw_output" 'Claim rest-api, transceiver so others see you are using them? [Y/n]'
  assert_contains "$(claim_file rest-api)" 'message=my fix'
  assert_contains "$(claim_file transceiver)" 'name=Test User'
  assert_equals '' "$(claim_file frontend)"
}

test_deploy_dry_run_warns_about_others_and_asks_nothing() {
  given_claim_setup
  given_repo rest-api
  given_claim rest-api 'Piotr Nowak' 60
  run_gw deploy alpha rest-api --dry-run
  assert_exit 0
  assert_contains "$gw_stderr" 'rest-api is claimed by Piotr Nowak'
  assert_contains "$gw_stderr" 'A real run asks before deploying over them.'
}

test_your_claims_are_yours_whatever_name_a_repo_sets_locally() {
  given_claim_setup
  given_repo rest-api
  git -C "$HOME/repos/rest-api" config user.name 'Work Name'
  given_claim rest-api 'Test User' 60
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_lacks "$gw_stderr" 'claimed by'
  assert_contains "$(cat "$GW_TEST_DIR/jrd/rest-api/.gw-deployed-by")" 'name=Test User'
}

test_claim_for_a_time_stores_when_it_ends() {
  given_claim_setup
  run_gw claim alpha rest-api --for 2h -m 'testing MTv2'
  assert_exit 0
  local until
  until=$(claim_file rest-api | sed -n 's/^until=//p')
  [[ $until == <-> ]] || fail "expected an until time, got: $until"
  (( until - EPOCHSECONDS > 7190 && until - EPOCHSECONDS <= 7200 )) || fail "expected about 2h from now, got: $until"
}

test_claim_for_needs_a_time() {
  given_claim_setup
  run_gw claim alpha rest-api --for soon
  assert_exit 2
  assert_contains "$gw_stderr" 'Not a time like 30m, 2h or 1d: soon'
}

test_claim_with_a_time_left_shows_it() {
  given_claim_setup
  given_repo rest-api
  given_claim rest-api 'Piotr Nowak' 60 'testing MTv2' 7230
  run_gw status alpha
  assert_contains "$gw_stderr" 'Piotr Nowak claimed rest-api 1m'
  assert_contains "$gw_stderr" 'ago, for 2h 00m more: testing MTv2'
  run_gw deploy alpha --dry-run rest-api
  assert_contains "$gw_stderr" 'ago, for 2h 00m more: testing MTv2'
}

test_claim_that_ran_out_is_ignored() {
  given_claim_setup
  given_repo rest-api
  given_claim rest-api 'Piotr Nowak' 7300 'testing MTv2' -100
  run_gw status alpha
  assert_lacks "$gw_stderr" 'Piotr Nowak'
  run_gw deploy alpha rest-api
  assert_exit 0
  assert_lacks "$gw_stderr" 'claimed by'
}
