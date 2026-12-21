gw_command status \
  summary 'Show what is deployed on a gateway and whether it runs' \
  usage '[gateway] [service...]' 'One gateway, a row per service' \
  usage '<gateway>,<gateway>... [service...]' 'Several gateways, a row per gateway and a column per service' \
  flag '-a --all' 'Also list disabled services, folders no unit runs, and td-* units with nothing deployed' \
  flag '-v --verbose' 'Explain the states below the table' \
  flag '-w --watch' 'Refresh every few seconds until Ctrl+C' \
  note 'Without services, lists what is deployed, most recent deploy first. Disabled services and' \
  note 'folders that no unit runs are hidden unless you add --all or name them.' \
  note 'DEPLOYED BY is filled in for deploys made with gw deploy. A + after the commit means' \
  note 'uncommitted changes were deployed on top of it.' \
  note 'Claims made with gw claim are listed below the table.' \
  note 'Several gateways are separated by commas, with no spaces, and are read at the same time.' \
  example 'gw status alpha' \
  example 'gw status alpha --all --verbose' \
  example 'gw status alpha --watch' \
  example 'gw status transceiver rest-api' \
  example 'gw status manta,jerzy,piotr transceiver rest-api'

GW_STATUS_WATCH_SECONDS=5

typeset -ga status_options=()
typeset -ga status_gateways=() status_addresses=() status_services=() status_outputs=() status_errors=() status_codes=()

cmd_status() {
  gw_parse_arguments status "$@"
  if [[ ${gw_arguments[1]:-} == *,* ]]; then
    status_many
    return
  fi
  gw_take_gateway status
  status_options=()
  if gw_has_flag --all; then
    status_options+=(--all)
  elif (( ${#gw_arguments} == 0 )); then
    status_options+=(--hide-inactive)
  fi
  if gw_has_flag --watch; then
    gw_watch "$GW_STATUS_WATCH_SECONDS" status_read status_show
  else
    status_read || exit 1
    status_show
  fi
}

status_read() {
  gw_read_status "${status_options[@]}" "${gw_arguments[@]}" && gw_read_claims "${gw_arguments[@]}"
}

status_show() {
  gw_print_status
  gw_print_claims
  if (( gw_status_hidden > 0 )); then
    gw_hint "$gw_status_hidden turned off or not a service, hidden. Show them with:" "gw status${gw_gateway_word:+ $gw_gateway_word} --all"
  fi
  if gw_has_flag --verbose; then gw_print_state_legend; fi
}

complete_status() {
  gw_complete_gateway_then gw_complete_linked_services "$@"
}

status_many() {
  local index
  status_take_gateways
  status_services=("${gw_arguments[@]}")
  status_options=()
  ! gw_has_flag --all || status_options+=(--all)
  if gw_has_flag --watch; then
    gw_watch "$GW_STATUS_WATCH_SECONDS" status_read_many status_show_many
    return
  fi
  status_read_many
  status_show_many
  for index in "${status_codes[@]}"; do
    (( index == 0 )) || exit 1
  done
}

status_take_gateways() {
  local word
  status_gateways=()
  status_addresses=()
  for word in ${(s:,:)gw_arguments[1]}; do
    gw_require_gateway_argument "$word"
    (( ! ${status_gateways[(Ie)$word]} )) || continue
    status_gateways+=("$word")
    status_addresses+=("$(gw_gateway_address "$word")")
  done
  shift gw_arguments
  gw_gateway=${(j:, :)status_gateways}
  gw_announce_gateway
}

status_read_many() {
  local index
  local -a pids=() arguments=("${status_options[@]}" "${status_services[@]}")
  gw_prepare_ssh
  for (( index = 1; index <= ${#status_addresses}; index++ )); do
    if [[ -z ${status_outputs[index]:-} ]]; then
      gw_temp_file
      status_outputs[index]=$REPLY
      gw_temp_file
      status_errors[index]=$REPLY
    fi
    gw_trace "ssh ${status_addresses[index]} sh -s --${arguments:+ ${(j: :)${(@q-)arguments}}} < lib/remote/status.sh"
    ssh -o BatchMode=yes "${GW_SSH_OPTIONS[@]}" "${status_addresses[index]}" sh -s -- "${(@qq)arguments}" \
      < "$GW_ROOT/lib/remote/status.sh" > "${status_outputs[index]}" 2> "${status_errors[index]}" &
    pids+=($!)
  done
  gw_spinner_start '' "Reading services on $gw_gateway" /dev/null
  for (( index = 1; index <= ${#pids}; index++ )); do
    status_codes[index]=0
    wait "${pids[index]}" || status_codes[index]=$?
  done
  gw_spinner_stop
}

status_show_many() {
  local index service line hide=0 cell
  local -a fields columns=() seen=() row
  local -A cells=()
  (( ${#status_services} > 0 )) || gw_has_flag --all || hide=1
  for (( index = 1; index <= ${#status_gateways}; index++ )); do
    (( status_codes[index] == 0 )) || continue
    for line in "${(@f)$(< "${status_outputs[index]}")}"; do
      [[ -n $line ]] || continue
      fields=("${(@ps:\t:)line}")
      service=${fields[1]}
      cells[$index/$service]=${fields[5]}
      [[ ${fields[2]} == - ]] || cells[$index/$service]="${fields[2]} ${fields[5]}"
      (( ${seen[(Ie)$service]} )) || seen+=("$service")
      if (( ! hide || ! ${GW_STATUS_HIDDEN_STATES[(Ie)${fields[5]}]} )); then
        (( ${columns[(Ie)$service]} )) || columns+=("$service")
      fi
    done
  done
  if (( ${#status_services} > 0 )); then
    columns=("${status_services[@]}")
  else
    columns=(${(io)columns})
  fi
  gw_status_hidden=0
  for service in "${seen[@]}"; do
    (( ${columns[(Ie)$service]} )) || gw_status_hidden+=1
  done

  if (( ${#columns} == 0 )); then
    gw_note "Nothing is deployed on $gw_gateway"
  else
    {
      print -r -- "GATEWAY"$'\t'"${(pj:\t:)columns}"
      for (( index = 1; index <= ${#status_gateways}; index++ )); do
        row=("${status_gateways[index]}")
        for service in "${columns[@]}"; do
          if (( status_codes[index] == 255 )); then
            cell=unreachable
          elif (( status_codes[index] != 0 )); then
            cell=error
          else
            cell=${cells[$index/$service]:--}
          fi
          row+=("$cell")
        done
        print -r -- "${(pj:\t:)row}"
      done
    } | gw_table status_style_grid_cell
  fi

  status_report_failures
  if (( gw_status_hidden > 0 )); then
    gw_hint "$gw_status_hidden turned off or not a service, hidden. Show them with:" "gw status ${(j:,:)status_gateways} --all"
  fi
  if gw_has_flag --verbose; then gw_print_state_legend; fi
}

status_report_failures() {
  local index line
  for (( index = 1; index <= ${#status_gateways}; index++ )); do
    if (( status_codes[index] == 255 )); then
      gw_error "Cannot reach ${status_addresses[index]} over ssh."
    elif (( status_codes[index] != 0 )); then
      while IFS= read -r line; do
        [[ -z $line || $line == "$GW_PROGRESS_PREFIX"* ]] || gw_error "${status_gateways[index]}: $line"
      done < "${status_errors[index]}"
    fi
  done
}

status_style_grid_cell() {
  local column=$1 cell=$2 state
  if (( column == 1 )); then
    REPLY=${C[address]}
  elif [[ $cell == unreachable || $cell == error ]]; then
    REPLY=${C[bad]}
  elif (( ${GW_STATES[(Ie)$cell]} )); then
    gw_state_color "$cell"
  else
    state=${cell#* }
    gw_state_color "$state"
    gw_styled_cell="${C[commit]}${cell%% *}${C[reset]} $REPLY$state${C[reset]}"
  fi
}
