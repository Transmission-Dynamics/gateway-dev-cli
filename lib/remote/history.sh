apps_dir=${GW_APPS_DIR:-/usr/jrd}
tab=$(printf '\t')

cd "$apps_dir" 2>/dev/null || { echo "No $apps_dir on this host, it does not look like a gateway" >&2; exit 1; }

[ $# -gt 0 ] || set -- $(for file in */.gw-deploy-log; do [ -f "$file" ] && echo "${file%/.gw-deploy-log}"; done)

# Lines: time, service, commit, name, uncommitted changes; newest first
for service in "$@"; do
  [ -f "$service/.gw-deploy-log" ] || continue
  awk -F "$tab" -v OFS="$tab" -v s="$service" 'NF >= 4 { print $1, s, $2, $3, $4 }' "$service/.gw-deploy-log"
done | sort -t "$tab" -k1,1nr
