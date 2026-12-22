gw_command health \
  summary 'Show CPU, memory, disks, temperature and memory per service of a gateway' \
  usage '[gateway]' '' \
  flag '-w --watch' 'Refresh every few seconds until Ctrl+C' \
  note 'Bars turn yellow and then red as CPU, memory or a disk gets close to full.' \
  note 'Journal says whether the logs are kept on disk or in memory, where they use RAM.' \
  example 'gw health alpha' \
  example 'gw health alpha --watch'

GW_HEALTH_WATCH_SECONDS=5
GW_HEALTH_BAR_WIDTH=10
GW_HEALTH_LOAD_HIGH_PERCENT=70
GW_HEALTH_LOAD_CRITICAL_PERCENT=100
GW_HEALTH_MEMORY_HIGH_PERCENT=70
GW_HEALTH_MEMORY_CRITICAL_PERCENT=85
GW_HEALTH_DISK_HIGH_PERCENT=75
GW_HEALTH_DISK_CRITICAL_PERCENT=90
GW_HEALTH_TEMPERATURE_HIGH_C=70
GW_HEALTH_TEMPERATURE_CRITICAL_C=80

typeset -gA health_values=()
typeset -ga health_disks=() health_services=()

cmd_health() {
  gw_parse_arguments health "$@"
  gw_take_gateway health
  (( ${#gw_arguments} == 0 )) || gw_usage_error health "gw health takes only a gateway, not: ${gw_arguments[*]}"
  if gw_has_flag --watch; then
    gw_watch "$GW_HEALTH_WATCH_SECONDS" health_fetch health_print_system
  else
    health_fetch || exit 1
    health_print_system
  fi
}

health_fetch() {
  gw_remote "Reading resources on $gw_gateway" health || return 1
  health_read "$gw_remote_output"
  gw_read_claims
}

complete_health() {
  gw_complete_gateway_then '' "$@"
}

health_read() {
  local line
  local -a fields
  health_values=()
  health_disks=()
  health_services=()
  for line in "${(@f)1}"; do
    [[ -n $line ]] || continue
    fields=("${(@ps:\t:)line}")
    case ${fields[1]} in
      uptime) health_values[uptime]=${fields[2]} ;;
      load) health_values[load]=${fields[2]}; health_values[cpus]=${fields[3]} ;;
      memory) health_values[memory_total]=${fields[2]}; health_values[memory_available]=${fields[3]} ;;
      disk) health_disks+=("${(pj:\t:)fields[2,-1]}") ;;
      tables) health_values[tables]=${fields[2]} ;;
      journal) health_values[journal]=${fields[2]}; health_values[journal_where]=${fields[3]} ;;
      temperature) health_values[temperature]=${fields[2]} ;;
      clock) health_values[clock]=${fields[2]} ;;
      service) health_services+=("${fields[3]}"$'\t'"${fields[2]}") ;;
    esac
  done
}

health_title() {
  print -r -- "${C[bold]}$1${C[reset]}${2:+  ${C[muted]}$2${C[reset]}}"
}

health_color_for() {
  local -i percent=$1 warning=$2 critical=$3
  REPLY=''
  if (( percent >= critical )); then REPLY=${C[bad]}; elif (( percent >= warning )); then REPLY=${C[caution]}; fi
}

health_meter() {
  local label=$1 detail=$3
  local -i percent=$2 warning=$4 critical=$5 filled
  local color empty_cells filled_cells blank=''
  health_color_for $percent $warning $critical
  color=$REPLY
  filled=$(( (percent + 5) / 10 ))
  (( percent == 0 || filled > 0 )) || filled=1
  (( filled <= GW_HEALTH_BAR_WIDTH )) || filled=$GW_HEALTH_BAR_WIDTH
  filled_cells=${(l:filled::█:)blank}
  empty_cells=${(l:GW_HEALTH_BAR_WIDTH - filled::░:)blank}
  print -r -- "  ${(r:9:)label}${color}${filled_cells}${C[reset]}${C[muted]}${empty_cells}${C[reset]}  ${color}${(l:3:)percent}%${C[reset]}  ${C[muted]}$detail${C[reset]}"
}

health_print_system() {
  local REPLY free total_label
  local -a fields
  local -i cpus=${health_values[cpus]:-1} total available
  gw_duration_label "${health_values[uptime]:-0}"
  health_title Resources "up $REPLY"

  local load_now=${${health_values[load]:-0}%% *}
  local -i cpu_percent=$(( load_now * 100 / cpus ))
  health_meter CPU $cpu_percent "load $load_now on $cpus CPUs" \
    $GW_HEALTH_LOAD_HIGH_PERCENT $GW_HEALTH_LOAD_CRITICAL_PERCENT

  total=$(( ${health_values[memory_total]:-0} * 1024 ))
  available=$(( ${health_values[memory_available]:-0} * 1024 ))
  if (( total > 0 )); then
    gw_size_label $available; free=$REPLY
    gw_size_label $total; total_label=$REPLY
    health_meter Memory $(( (total - available) * 100 / total )) "$free free of $total_label" \
      $GW_HEALTH_MEMORY_HIGH_PERCENT $GW_HEALTH_MEMORY_CRITICAL_PERCENT
  fi

  local disk label
  for disk in "${health_disks[@]}"; do
    fields=("${(@ps:\t:)disk}")
    (( fields[2] > 0 )) || continue
    if [[ ${fields[1]} == / ]]; then label=System; else label='SD card'; fi
    gw_size_label $(( (fields[2] - fields[3]) * 1024 ))
    free="$REPLY free"
    if [[ $label == 'SD card' && -n ${health_values[tables]:-} ]]; then
      gw_size_label $(( health_values[tables] * 1024 ))
      free+=", tables $REPLY"
    fi
    health_meter "$label" $(( fields[3] * 100 / fields[2] )) "$free" \
      $GW_HEALTH_DISK_HIGH_PERCENT $GW_HEALTH_DISK_CRITICAL_PERCENT
  done
  health_print_system_details
  health_print_services
  gw_print_claims
}

health_line() {
  print -r -- "  ${(r:9:)1}${2}${3}${C[reset]}${4:+  ${C[muted]}$4${C[reset]}}"
}

health_print_system_details() {
  local REPLY
  local -i celsius
  if [[ -n ${health_values[journal]:-} ]]; then
    gw_size_label ${health_values[journal]}
    if [[ ${health_values[journal_where]} == disk ]]; then
      health_line Journal '' "$REPLY" 'kept on disk'
    else
      health_line Journal '' "$REPLY" 'kept in memory, uses RAM'
    fi
  fi
  if [[ ${health_values[temperature]:-} == <-> ]]; then
    celsius=$(( (health_values[temperature] + 500) / 1000 ))
    REPLY=''
    if (( celsius >= GW_HEALTH_TEMPERATURE_CRITICAL_C )); then
      REPLY=${C[bad]}
    elif (( celsius >= GW_HEALTH_TEMPERATURE_HIGH_C )); then
      REPLY=${C[caution]}
    fi
    health_line Temp "$REPLY" "$celsius °C"
  fi
  case ${health_values[clock]:-} in
    yes) health_line Clock '' synced ;;
    no) health_line Clock "${C[bad]}" 'not synced' 'NTP has not set the time, timestamps may be wrong' ;;
  esac
}

health_print_services() {
  (( ${#health_services} > 0 )) || return 0
  local entry name REPLY
  local -a fields
  local -i width=0 total=$(( ${health_values[memory_total]:-0} * 1024 ))
  for entry in "${health_services[@]}"; do
    name=${entry#*$'\t'}
    (( ${#name} <= width )) || width=${#name}
  done
  print
  health_title 'Memory by service'
  for entry in ${(On)health_services}; do
    fields=("${(@ps:\t:)entry}")
    gw_size_label ${fields[1]}
    REPLY=${(l:7:)REPLY}
    (( total == 0 )) || REPLY+="  ${C[muted]}${(l:3:)$(( fields[1] * 100 / total ))}%${C[reset]}"
    print -r -- "  ${C[service]}${(r:width:)fields[2]}${C[reset]}  $REPLY"
  done
}
