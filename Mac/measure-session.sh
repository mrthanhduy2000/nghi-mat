#!/bin/bash
# Include the existing launch agent. Does not launch, restart or stop the app.
set -euo pipefail
cd "$(dirname "$0")"
seconds=${1:-60}
[[ "$seconds" =~ ^[1-9][0-9]{0,3}$ ]] && ((seconds <= 3600)) || {
  echo 'Chọn từ 1 đến 3600 mẫu.' >&2
  exit 1
}
job=$(launchctl print "gui/$(id -u)/vn.cagao.nghimat")
dir="$HOME/Library/Application Support/NghiMatMac"
grep -Fq "$dir/worker.sh" <<<"$job"
worker=$(awk '$1 == "pid" && $2 == "=" {print $3; exit}' <<<"$job")
app=$(awk 'NR == 1 {print $2}' "$dir/ready")
[[ "$worker" =~ ^[1-9][0-9]*$ && "$app" =~ ^[1-9][0-9]*$ && "$worker" != "$app" ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clang -O2 -Wall -Wextra -Werror measure-live.c -o "$work/meter"
"$work/meter" --session "$worker" "$seconds" "$app"
