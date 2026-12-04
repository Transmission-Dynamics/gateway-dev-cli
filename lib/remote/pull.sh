apps_dir=${GW_APPS_DIR:-/usr/jrd}
channel=$1
shift
test_builds_port=3347
prod_builds_port=3346
last_lines_on_failure=25

cd "$apps_dir/dld-apps" 2>/dev/null || { echo "No $apps_dir/dld-apps on this gateway, so there is no updater to pull with" >&2; exit 1; }

apps=''
for service in "$@"; do apps="$apps td-$service"; done

configured_origin=$(sed -n 's/^MAIN_GDN_URL_ORIGIN=//p' "$apps_dir/config/td.env" 2>/dev/null | tr -d "\"'" | tail -n 1)
build_server_host=${configured_origin%:[0-9]*}
[ -n "$build_server_host" ] || build_server_host='http://10.8.0.1'

if [ "$channel" = test ]; then
  set -- env TD_TEST_SYSTEM=1 MAIN_GDN_URL_ORIGIN="$build_server_host:$test_builds_port" \
    ./node apps.js update --risky $apps
else
  set -- env TD_TEST_SYSTEM=0 MAIN_GDN_URL_ORIGIN="$build_server_host:$prod_builds_port" \
    ./node apps.js update --risky --release "$channel" $apps
fi

confirm_staging_prompt() { echo y; }

run_showing_progress() {
  log=$(mktemp)
  exit_code_file=$(mktemp)
  { confirm_staging_prompt | sudo "$@"; echo $? > "$exit_code_file"; } 2>&1 | tee "$log" |
    while IFS= read -r line; do echo "progress: $line" >&2; done
  exit_code=$(cat "$exit_code_file")
  [ "$exit_code" = 0 ] || tail -n "$last_lines_on_failure" "$log" >&2
  rm -f "$log" "$exit_code_file"
  return "$exit_code"
}

echo "progress: downloading$apps ($channel)" >&2
run_showing_progress "$@"
