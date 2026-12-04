gw_command pull \
  summary 'Install builds from AWS on a gateway, as the CI uploaded them' \
  usage '[gateway] <service>...' 'Install the newest test build: the last push to the test branch' \
  usage '[gateway] <service>@<stable|candidate|staging>...' 'Install the build of that release channel' \
  flag '-y --yes' 'Pull over services someone else deployed or claimed without asking' \
  note 'Runs the gateway'"'"'s own updater (/usr/jrd/dld-apps) for the services you list, on any gateway:' \
  note 'the channel is chosen for this one run, td.env is not changed.' \
  note 'The test branch is reset to main every Monday, so the newest test build may be main.' \
  note 'Before pulling over a service someone else deployed or claimed, gw asks, as gw deploy does.' \
  example 'gw pull alpha transceiver' \
  example 'gw pull alpha rest-api@stable frontend@stable' \
  example 'gw pull rest-api@candidate frontend'

GW_PULL_CHANNELS=(test stable candidate staging)

typeset -gA pull_channels=()

cmd_pull() {
  local retry="gw pull ${(j: :)${(q-)@}} --yes"
  gw_parse_arguments pull "$@"
  ! gw_only_a_gateway_given || gw_usage_error pull 'No services given, nothing pulled.'
  pull_take_gateway
  pull_select "${gw_arguments[@]}"

  gw_require_reachable
  deploy_confirm_over_others "$retry"
  local channel exit_code=0
  local -a services pulled=()
  for channel in "${GW_PULL_CHANNELS[@]}"; do
    services=(${(k)pull_channels[(R)$channel]})
    services=(${deploy_services:*services})
    (( ${#services} )) || continue
    if gw_remote "Pulling ${(j:, :)services} ($channel build) on $gw_gateway" pull "$channel" "${services[@]}"; then
      gw_ok "Pulled ${E[service]}${(j:, :)services}${E[reset]} ${E[muted]}($channel build)${E[reset]}"
      pulled+=("${services[@]}")
    else
      gw_error "Pulling ${(j:, :)services} failed."
      exit_code=1
    fi
  done
  local service
  for service in "${pulled[@]}"; do deploy_record "$service"; done

  print -u2
  gw_show_status "${deploy_services[@]}" || exit 1
  exit $exit_code
}

complete_pull() {
  gw_complete_gateway_then gw_complete_linked_services "$@"
}

# A first argument like rest-api@stable is a service, not a user@host address
pull_take_gateway() {
  local first=${gw_arguments[1]:-}
  if [[ $first == *@* ]] && ! gw_is_alias "$first" && (( ${GW_PULL_CHANNELS[(Ie)${first#*@}]} )); then
    gw_use_session_gateway pull
    return
  fi
  gw_take_gateway pull
}

pull_select() {
  local argument service channel
  for argument in "$@"; do
    service=${argument%%@*}
    channel=test
    [[ $argument != *@* ]] || channel=${argument#*@}
    (( ${GW_PULL_CHANNELS[(Ie)$channel]} )) ||
      gw_usage_error pull "Unknown release channel in $argument: use @stable, @candidate or @staging, or no @ for the test build"
    pull_channels[$service]=$channel
    (( ${deploy_services[(Ie)$service]} )) || deploy_services+=("$service")
  done
}
