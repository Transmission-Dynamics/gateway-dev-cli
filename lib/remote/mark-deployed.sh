apps_dir=${GW_APPS_DIR:-/usr/jrd}
service=$1
name=$(printf '%s' "$2" | tr '\t\n' '  ')
dirty=${3:-0}
deployed_at=${4:-}
kept_lines=50

cd "$apps_dir/$service" 2>/dev/null || { echo "No $apps_dir/$service on this host" >&2; exit 1; }
[ -f version ] || { echo "No version file in $apps_dir/$service" >&2; exit 1; }

{
  printf 'name=%s\n' "$name"
  printf 'commit=%s\n' "$(head -n 1 version)"
  printf 'version_mtime=%s\n' "$(stat -c %Y version)"
  printf 'dirty=%s\n' "$dirty"
} > .gw-deployed-by.tmp && mv .gw-deployed-by.tmp .gw-deployed-by

# One line per deploy: time from the Mac, commit, name, uncommitted changes
[ -z "$deployed_at" ] || {
  printf '%s\t%s\t%s\t%s\n' "$deployed_at" "$(head -n 1 version)" "$name" "$dirty" >> .gw-deploy-log
  tail -n "$kept_lines" .gw-deploy-log > .gw-deploy-log.tmp && mv .gw-deploy-log.tmp .gw-deploy-log
}
