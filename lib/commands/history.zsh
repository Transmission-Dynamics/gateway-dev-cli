gw_command history \
  summary 'Show the recent deploys made with gw deploy on a gateway' \
  usage '[gateway] [service...]' '' \
  flag '-n --lines <count>' 'How many deploys to show (default 20)' \
  note 'Newest first. Each service keeps its last 50 deploys made with gw deploy; deploys made' \
  note 'another way are not listed. A + after the commit means uncommitted changes went with it.' \
  note 'To go back to an earlier commit: gw deploy <service>@<commit>.' \
  example 'gw history alpha' \
  example 'gw history alpha rest-api -n 5'

GW_HISTORY_DEFAULT_LINES=20

cmd_history() {
  gw_parse_arguments history "$@"
  gw_flag_value --lines "$GW_HISTORY_DEFAULT_LINES"
  [[ $REPLY == <1-> ]] || gw_usage_error history "Not a number of deploys: $REPLY"
  local -i lines=$REPLY
  gw_take_gateway history
  gw_remote "Reading deploys on $gw_gateway" history "${gw_arguments[@]}" || exit 1
  if [[ -z $gw_remote_output ]]; then
    gw_note "No deploy made with gw deploy is recorded on $gw_gateway yet"
    return
  fi
  history_print "${(@)${(@f)gw_remote_output}[1,lines]}"
}

history_print() {
  local line deployed commit
  local -a fields
  {
    printf 'DEPLOYED (UTC)\tSERVICE\tCOMMIT\tDEPLOYED BY\n'
    for line in "$@"; do
      fields=("${(@ps:\t:)line}")
      TZ=UTC strftime -s deployed '%Y-%m-%d %H:%M' "${fields[1]}"
      commit=${fields[3][1,8]}
      [[ ${fields[5]:-0} == 0 ]] || commit+=+
      printf '%s\t%s\t%s\t%s\n' "$deployed" "${fields[2]}" "$commit" "${fields[4]}"
    done
  } | gw_table history_style_cell
}

history_style_cell() {
  case $1 in
    1) REPLY=${C[muted]} ;;
    2) REPLY=${C[service]} ;;
    3) REPLY=${C[commit]} ;;
    4) REPLY=${C[person]} ;;
  esac
}

complete_history() {
  gw_complete_gateway_then gw_complete_linked_services "$@"
}
