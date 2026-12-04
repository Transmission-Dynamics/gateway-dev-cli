apps_dir=${GW_APPS_DIR:-/usr/jrd}
channel=$1
shift

cd "$apps_dir/dld-apps" 2>/dev/null || { echo "No $apps_dir/dld-apps on this gateway, so there is no updater to pull with" >&2; exit 1; }

apps=''
for service in "$@"; do apps="$apps td-$service"; done

# The test and prod servers share a host and differ by port: 3347 serves test builds, 3346 prod
origin=$(sed -n 's/^MAIN_GDN_URL_ORIGIN=//p' "$apps_dir/config/td.env" 2>/dev/null | tr -d "\"'" | tail -n 1)
[ -n "$origin" ] || origin='http://10.8.0.1:3346'
case $origin in *:[0-9]*) origin=${origin%:*} ;; esac

echo "progress: downloading$apps ($channel)" >&2
# Settings given here win over td.env for this run only; --risky lets a named GSM app through
if [ "$channel" = test ]; then
  set -- env TD_TEST_SYSTEM=1 MAIN_GDN_URL_ORIGIN="$origin:3347" ./node apps.js update --risky $apps
else
  set -- env TD_TEST_SYSTEM=0 MAIN_GDN_URL_ORIGIN="$origin:3346" ./node apps.js update --risky --release "$channel" $apps
fi
# The updater asks before installing a staging build; naming @staging is the answer.
# Its output becomes progress lines, and its last lines are repeated if it fails.
log=$(mktemp)
status=$(mktemp)
{ echo y | sudo "$@"; echo $? > "$status"; } 2>&1 | tee "$log" |
  while IFS= read -r line; do echo "progress: $line" >&2; done
if [ "$(cat "$status")" != 0 ]; then
  tail -n 25 "$log" >&2
  rm -f "$log" "$status"
  exit 1
fi
rm -f "$log" "$status"
