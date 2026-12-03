gw_command claim \
  summary 'Claim services on a gateway so others see you are using them' \
  usage '[gateway] [service...]' 'Claim the listed services, or every deployed one' \
  usage '[gateway] --release [service...]' 'Remove your claims, all of them when no service is listed' \
  flag '-m --message <text>' 'What you are doing; asked for in a terminal when left out' \
  flag '-r --release' 'Remove your claims instead of claiming' \
  flag '-y --yes' 'Take over the claims of others without asking' \
  note 'Claims show on gw status, health and devices, and gw deploy asks before deploying over them.' \
  note 'A claim stays until you release it or someone takes it over.' \
  example 'gw claim alpha -m "testing MTv2 until 17:00"' \
  example 'gw claim alpha rest-api frontend' \
  example 'gw claim alpha --release'

cmd_claim() {
  local retry="gw claim ${(j: :)${(q-)@}} --yes"
  gw_parse_arguments claim "$@"
  gw_take_gateway claim
  gw_person
  if gw_has_flag --release; then
    claim_release "$REPLY"
  else
    claim_take "$REPLY" "$retry"
  fi
}

complete_claim() {
  gw_complete_gateway_then gw_complete_linked_services "$@"
}

claim_take() {
  local me=$1 retry=$2 line message
  local -i failed=0
  local -a fields others=() claimed
  gw_read_claims "${gw_arguments[@]}" || exit 1
  for line in "${(@f)gw_claims_output}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    [[ ${fields[2]} != "$me" ]] || continue
    gw_claim_warning "$line"
    others+=("$REPLY")
  done
  if (( ${#others} > 0 )); then
    for line in "${others[@]}"; do gw_warn "$line"; done
    gw_confirm_over_others 'Take it over? [y/N]' "$retry"
  fi

  gw_flag_value --message ''
  message=$REPLY
  if [[ -z $message ]] && gw_can_ask; then
    gw_ask_text 'Message (Enter to skip):'
    message=$REPLY
  fi

  gw_remote "Claiming on $gw_gateway" claim set "$me" "$EPOCHSECONDS" "$message" "${gw_arguments[@]}" || failed=1
  claimed=(${(f)gw_remote_output})
  if (( ${#claimed} == 0 )); then
    (( failed )) || gw_note "Nothing is deployed on $gw_gateway, nothing claimed"
    exit $failed
  fi
  gw_ok "Claimed ${E[service]}${(j:, :)claimed}${E[reset]} on ${E[address]}$gw_gateway${E[reset]}"
  gw_hint 'Release it with:' "gw claim${gw_gateway_word:+ $gw_gateway_word} --release"
  exit $failed
}

claim_release() {
  local me=$1 line
  local -a fields released=() kept=()
  gw_remote "Releasing claims on $gw_gateway" claim release "$me" "${gw_arguments[@]}" || exit 1
  for line in "${(@f)gw_remote_output}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    case ${fields[1]} in
      released) released+=("${fields[2]}") ;;
      kept) kept+=("${fields[2]}"); gw_warn "${fields[2]} is claimed by ${fields[3]}, not you, so it stays claimed" ;;
    esac
  done
  if (( ${#released} > 0 )); then
    gw_ok "Released ${E[service]}${(j:, :)released}${E[reset]} on ${E[address]}$gw_gateway${E[reset]}"
  elif (( ${#kept} == 0 )); then
    gw_note "You have no claims on $gw_gateway"
  fi
}
