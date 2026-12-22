tables_dir=${GW_TABLES_DIR:-/media/sdcard/tables}
proc_dir=${GW_PROC_DIR:-/proc}
sys_dir=${GW_SYS_DIR:-/sys}
log_dir=${GW_LOG_DIR:-/var/log}

printf 'uptime\t%s\n' "$(cut -d. -f1 "$proc_dir/uptime")"
printf 'load\t%s\t%s\n' "$(cut -d' ' -f1-3 "$proc_dir/loadavg")" "$(nproc)"
awk '/^MemTotal:/ { total = $2 } /^MemAvailable:/ { available = $2 } END { printf "memory\t%d\t%d\n", total, available }' "$proc_dir/meminfo"

for mount in "$tables_dir" /; do
  df -Pk "$mount" 2>/dev/null | awk -v mount="$mount" 'NR == 2 { printf "disk\t%s\t%d\t%d\n", mount, $2, $3 }'
done

tables_kb=$(du -sk "$tables_dir" 2>/dev/null | cut -f1)
[ -z "$tables_kb" ] || printf 'tables\t%s\n' "$tables_kb"

journal_bytes=$(journalctl --disk-usage 2>/dev/null | awk '
  { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9.]+[BKMGT]$/) { size = $i } }
  END {
    if (size == "") exit
    unit = substr(size, length(size)); n = substr(size, 1, length(size) - 1)
    factor = 1
    if (unit == "K") factor = 1024; else if (unit == "M") factor = 1048576
    else if (unit == "G") factor = 1073741824; else if (unit == "T") factor = 1099511627776
    printf "%d", n * factor
  }')
if [ -n "$journal_bytes" ]; then
  if [ -d "$log_dir/journal" ]; then where=disk; else where=memory; fi
  printf 'journal\t%s\t%s\n' "$journal_bytes" "$where"
fi

temperature=$(cat "$sys_dir/class/thermal/thermal_zone0/temp" 2>/dev/null) || temperature=''
[ -z "$temperature" ] || printf 'temperature\t%s\n' "$temperature"

synced=$(timedatectl show -p NTPSynchronized --value 2>/dev/null) || synced=''
[ -z "$synced" ] || printf 'clock\t%s\n' "$synced"

units=$(systemctl list-units --no-legend --plain --state=active --type=service 'td-*' 2>/dev/null | awk '{ print $1 }')
[ -n "$units" ] || exit 0
systemctl show -p Id,MainPID,MemoryCurrent $units |
  awk -F= '
    /^$/ { if (id != "") print id, pid, memory; id = ""; pid = 0; memory = "" ; next }
    $1 == "Id" { id = $2 } $1 == "MainPID" { pid = $2 } $1 == "MemoryCurrent" { memory = $2 }
    END { if (id != "") print id, pid, memory }
  ' |
  while read -r unit pid memory; do
    case $memory in
      ''|*[!0-9]*|????????????????*) memory='' ;;
    esac
    if [ -z "$memory" ] && [ "${pid:-0}" -gt 0 ]; then
      rss=$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ')
      [ -z "$rss" ] || memory=$((rss * 1024))
    fi
    [ "${memory:-0}" -gt 0 ] || continue
    name=${unit#td-}
    printf 'service\t%s\t%s\n' "${name%.service}" "$memory"
  done
