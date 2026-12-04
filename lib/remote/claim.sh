apps_dir=${GW_APPS_DIR:-/usr/jrd}
tab=$(printf '\t')
action=$1
shift

cd "$apps_dir" 2>/dev/null || { echo "No $apps_dir on this host, it does not look like a gateway" >&2; exit 1; }

one_line() { printf '%s' "$1" | tr '\t\n' '  '; }
field() { sed -n "s/^$1=//p" "$2" | head -n 1; }
claimed_services() { for file in */.gw-claim; do [ -f "$file" ] && echo "${file%/.gw-claim}"; done; }

case $action in
  list)
    [ $# -gt 0 ] || set -- $(claimed_services)
    for service in "$@"; do
      file=$service/.gw-claim
      [ -f "$file" ] || continue
      printf '%s\t%s\t%s\t%s\t%s\n' "$service" "$(field name "$file")" "$(field since "$file")" "$(field message "$file")" "$(field until "$file")"
    done
    ;;
  set)
    name=$(one_line "$1")
    since=$2
    until=$3
    message=$(one_line "$4")
    shift 4
    [ $# -gt 0 ] || set -- $(for dir in */; do [ -f "$dir/version" ] && echo "${dir%/}"; done)
    failed=0
    for service in "$@"; do
      if [ ! -d "$service" ]; then
        echo "Nothing is deployed for $service on this gateway, so it was not claimed" >&2
        failed=1
        continue
      fi
      printf 'name=%s\nsince=%s\nuntil=%s\nmessage=%s\n' "$name" "$since" "$until" "$message" > "$service/.gw-claim.tmp" &&
        mv "$service/.gw-claim.tmp" "$service/.gw-claim" && echo "$service"
    done
    exit $failed
    ;;
  release)
    name=$(one_line "$1")
    shift
    [ $# -gt 0 ] || set -- $(claimed_services)
    for service in "$@"; do
      file=$service/.gw-claim
      [ -f "$file" ] || continue
      owner=$(field name "$file")
      if [ "$owner" = "$name" ]; then
        rm -f "$file" && echo "released$tab$service"
      else
        echo "kept$tab$service$tab$owner"
      fi
    done
    ;;
  *)
    echo "Unknown claim action: $action" >&2
    exit 2
    ;;
esac
