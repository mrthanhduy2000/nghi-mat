#!/bin/bash
# Use a disposable HOME, never operating the current user's launchd jobs.
set -euo pipefail
cd "$(dirname "$0")/.."
# A legacy binary does not implement the installer helper, and could treat
# the new CLI arguments as a request to launch the GUI.
[[ $(plutil -extract CFBundleShortVersionString raw Mac/NghiMat.app/Contents/Info.plist) == 6.3.0 ]] ||
  { echo "Hãy biên dịch Nghỉ Mắt 6.3.0 trước khi kiểm thử bộ cài." >&2; exit 1; }
tmp=$(mktemp -d "${TMPDIR:-/tmp}/NghiMatTests.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" PATH="$tmp:$PATH" TEST_PID="$$"
support="$HOME/Library/Application Support"
data="$support/NghiMatMac"
mkdir -p "$data" "$HOME/.Trash"
echo '{"work":20,"far":20,"closed":20}' >"$data/durations.json"
echo manual >"$data/next-mode.txt"
echo '[]' >"$data/history.json"
echo '{"held":true}' >"$data/manual-wait.json"
echo '{"days":{},"since":"2026-12-29"}' >"$data/break-counts.json"
cat >"$tmp/launchctl" <<'EOF'
#!/bin/bash
dir="$HOME/Library/Application Support/NghiMatMac"
case "$1" in
print)
  [[ -f "$HOME/job" ]] || exit 1
  if [[ -f "$HOME/waiting" ]]; then
    echo "state = running"; echo "pid = 999999"
  elif [[ -f "$dir/ready" ]]; then echo "state = running"
  else echo "state = not running"; fi;;
print-disabled)
  if [[ -f "$HOME/disabled" ]]; then echo '"vn.cagao.nghimat" => disabled'; fi;;
enable) rm -f "$HOME/disabled";;
disable) touch "$HOME/disabled";;
bootstrap|kickstart)
  if [[ -e "$HOME/fail" ]]; then rm -f "$HOME/fail"; exit 1; fi
  [[ ! -e "$HOME/disabled" ]] || exit 1
  touch "$HOME/job"
  if [[ -e "$dir/login-off" && ! -e "$dir/start.once" ]]; then exit 0; fi
  rm -f "$dir/start.once"
  version=$(plutil -extract CFBundleShortVersionString raw "$dir/NghiMat.app/Contents/Info.plist")
  if [[ -f "$HOME/migration-failure" ]]; then
    echo damaged >"$dir/history-v5.sqlite"
    echo transient >"$dir/history-v5.sqlite-journal"
    echo '[]' >"$dir/history.json"
    echo pending >"$dir/history-pending/new.json"
    echo replaced >"$dir/session-v5.json"
    rm -f "$HOME/migration-failure"
    version=3.1.1
  fi
  if [[ -f "$HOME/migration-warning" ]]; then
    echo 'Cần kiểm tra dữ liệu đã chuyển' >"$dir/install-warning.txt"
    rm -f "$HOME/migration-warning"
  elif [[ -f "$HOME/no-report" ]]; then
    rm -f "$HOME/no-report"
  else
    rm -f "$dir/install-warning.txt"
  fi
  if [[ -f "$HOME/mismatch" ]]; then version=3.1.1; rm -f "$HOME/mismatch"; fi
  echo "$version $TEST_PID" >"$dir/ready"
  echo "OK" >"$dir/status.txt"
  echo "$1" >>"$HOME/starts";;
bootout)
  if [[ -f "$HOME/fail-bootout" ]]; then rm -f "$HOME/fail-bootout"; exit 1; fi
  rm -f "$HOME/job" "$dir/ready" "$HOME/waiting";;
*) exit 1;;
esac
EOF
cat >"$tmp/pgrep" <<'EOF'
#!/bin/bash
[[ -f "$HOME/waiting" && "$*" == "-P 999999 -x sleep" ]]
EOF
cat >"$tmp/cp" <<'EOF'
#!/bin/bash
if [[ -f "$HOME/fail-copy" && "$2" == */NghiMatMac/history.json ]]; then
  echo yes >>"$HOME/injected"
  case $(cat "$HOME/fail-copy") in
    deny) exit 1;;
    truncate) : >"$3"; exit 1;;
    silent) : >"$3"; exit 0;;
    cancel) kill -TERM "$PPID"; exit 1;;
  esac
fi
exec /bin/cp "$@"
EOF
cat >"$tmp/open" <<'EOF'
#!/bin/bash
# No real app launch in case the original LaunchAgent plist goes missing.
exit 1
EOF
chmod +x "$tmp/launchctl" "$tmp/pgrep" "$tmp/cp" "$tmp/open"
for name in launchctl pgrep cp open; do [[ $(command -v "$name") == "$tmp/$name" ]]; done
script=./NghiMat-Mac-LuuChayNgay.sh
pass() { echo "PASS $*"; }
expect_failure() {
  if "$script" "$@"; then echo "Thiếu lỗi dự kiến cho $*" >&2; exit 1; fi
  [[ ! -e "$data/flush.request" && ! -e "$data/upgrade.request" && ! -e "$support/.NghiMatMac-installer.lock" ]]
  [[ ! -e "$HOME/fail" && ! -e "$HOME/fail-bootout" && ! -e "$HOME/mismatch" && ! -e "$HOME/migration-failure" ]]
}
live() { grep -q '^6[.]3[.]0 ' "$data/ready" && [[ -f "$HOME/job" ]]; }
# The stub application answers only after it has saved an in-progress segment.
# Simulate a real process with the live parent PID rather than a stale string.
respond() {
  (
    for ((i=0;i<400;i++)); do
      if [[ -e "$data/flush.request" ]]; then
        if [[ -f "$HOME/slow" ]]; then sleep 1; fi
        if [[ -e "$data/upgrade.request" ]]; then
          echo '{"at":100000,"remaining":321000,"phase":3,"kind":0}' >"$data/upgrade-session.json"
        fi
        echo '[{"start":1000,"end":1200,"reason":"Đóng hoặc cập nhật ứng dụng"}]' >"$data/history.json"
        rm -f "$data/flush.request"
        if [[ -f "$HOME/fail-bootout" ]]; then sleep .6; fi
        rm -f "$data/ready"
        exit 0
      fi
      sleep .05
    done
    exit 1
  ) &
  simulator=$!
}
shlock -p "$$" -f "$support/.NghiMatMac-installer.lock"
if "$script" install; then exit 1; fi
[[ -e "$support/.NghiMatMac-installer.lock" && ! -d "$data/NghiMat.app" ]]
rm "$support/.NghiMatMac-installer.lock"
pass 'Không chạy hai lần cập nhật đồng thời'
exec 8>>"$support/.NghiMatMac-installer.guard"
lockf -s -t 0 8
expect_failure install
exec 8>&-
pass 'Khóa hệ thống ngăn hai bộ cài tranh chấp'
(
  export HOME="$tmp/exchange"
  root="$HOME/Library/Application Support"
  active="$root/NghiMatMac"
  saved="$root/NghiMatMac-backup.abc123"
  mkdir -p "$active" "$saved/data"
  chmod 700 "$saved"
  echo original >"$active/state"
  echo candidate >"$saved/data/state"
  a=$(stat -f '%d:%i' "$active")
  b=$(stat -f '%d:%i' "$saved/data")
  swap() {
    ./Mac/NghiMat.app/Contents/MacOS/NghiMat --installer-exchange NghiMatMac-backup.abc123 swap "$@"
  }
  if swap "$a" "$b"; then exit 1; fi
  touch "$saved/.protected-nghimat"
  if swap "$b" "$a"; then exit 1; fi
  grep -q original "$active/state"
  pass 'Từ chối hoán đổi khi thiếu dấu bảo vệ hoặc sai thư mục'
  # No completion callback or cleanup after swap. Both locations must be
  # complete and recognizable on a new invocation, in either direction.
  swap "$a" "$b"
  grep -q candidate "$active/state"
  grep -q original "$saved/data/state"
  swap "$b" "$a"
  grep -q original "$active/state"
  grep -q candidate "$saved/data/state"
  pass 'Hoán đổi và hoàn nguyên trên hệ tệp thật đều giữ nguyên hai thư mục'
  mv "$active" "$root/preexisting"
  if "$script" install; then exit 1; fi
  [[ ! -e "$active" ]]
  grep -q candidate "$saved/data/state"
  pass 'Không tạo lịch sử trống khi tìm thấy bản được bảo vệ sau gián đoạn'
)
echo 99999999 >"$support/.NghiMatMac-installer.lock"
touch "$HOME/fail"
expect_failure install --new
pass 'Bộ cài mới tự nhận lại khóa khi tiến trình cũ đã mất'
grep -q '"closed":20' "$data/durations.json"
grep -q 'true' "$data/manual-wait.json"
[[ ! -d "$data/NghiMat.app" && ! -e "$HOME/job" ]]
pass 'Phục hồi khi bootstrap thất bại'
touch "$HOME/mismatch"
expect_failure install --new
grep -q '"closed":20' "$data/durations.json"
[[ ! -d "$data/NghiMat.app" && ! -e "$HOME/job" ]]
pass 'Từ chối phiên bản sai và khôi phục trạng thái cũ'
mkdir -p "$support/NghiMatMac-backup.IGNORE/data"
./Cap-nhat-Nghi-Mat.command
live
grep -q '"closed":20' "$data/durations.json"
grep -q 'true' "$data/manual-wait.json"
grep -q manual "$data/next-mode.txt"
codesign --verify --strict "$data/NghiMat.app"
pass 'Cài bằng tệp command giữ lịch hai bước và chờ thủ công'
[[ -d "$support/NghiMatMac-backup.IGNORE/data" ]]
grep -q '^vn.cagao.nghimat' "$HOME/.Trash"/NghiMatMac-backup.*/.verified-nghimat
pass 'Dọn bản đã xác minh vào Thùng rác và giữ thư mục trùng tên'
prior=$(stat -f '%d:%i' "$data")
launches=$(wc -l <"$HOME/starts")
trash_count=$(find "$HOME/.Trash" -name .verified-nghimat | wc -l)
./Cap-nhat-Nghi-Mat.command
live
[[ $(stat -f '%d:%i' "$data") == "$prior" && $(wc -l <"$HOME/starts") == "$launches" ]]
[[ ! -e "$data/flush.request" && ! -e "$data/upgrade.request" ]]
[[ $(find "$HOME/.Trash" -name .verified-nghimat | wc -l) == "$trash_count" ]]
pass 'Mở lại đúng bộ cài không dừng đồng hồ, tạo bản sao hoặc khởi động thêm'
echo '# stale worker' >>"$data/worker.sh"
respond
./Cap-nhat-Nghi-Mat.command
wait "$simulator"
live
! grep -q 'stale worker' "$data/worker.sh" || exit 1
[[ $(stat -f '%d:%i' "$data") != "$prior" && $(wc -l <"$HOME/starts") -gt "$launches" ]]
pass 'Cùng mã nhưng tiến trình giám sát đã đổi thì sửa lại thay vì bỏ qua'
echo "3.1.1 $$" >"$data/ready"
respond
"$script" install
wait "$simulator"
live
grep -q '321000' "$data/upgrade-session.json"
grep -q 'cập nhật' "$data/history.json"
grep -q 'cập nhật' "$support"/NghiMatMac-backup.*/data/history.json
[[ ! -f "$data/flush.request" && ! -f "$data/upgrade.request" ]]
pass 'Mô phỏng bản 3.1.1 đang chạy chốt nhật ký, sao lưu và chuyển phiên'
touch "$HOME/migration-warning"
prior=$(stat -f '%d:%i' "$data")
respond
"$script" install --cleanup
wait "$simulator"
live
grep -q 'cập nhật' "$support"/NghiMatMac-backup.*/data/history.json
protected=
for candidate in "$support"/NghiMatMac-backup.*/data; do
  if [[ $(stat -f '%d:%i' "$candidate") == "$prior" ]]; then protected="$(dirname "$candidate")/.protected-nghimat"; fi
done
[[ -f "$protected" && -f "$data/install-warning.txt" && ! -e "$HOME/migration-warning" ]]
pass 'Giữ bản sao nếu ứng dụng mới cảnh báo khi chuyển dữ liệu'
touch "$HOME/no-report"
respond
"$script" install --cleanup
wait "$simulator"
live
grep -q 'Chưa xác nhận' "$data/install-warning.txt"
[[ -f "$protected" && ! -e "$HOME/no-report" ]]
pass 'Chưa xác nhận đọc dữ liệu thì không dọn bản sao'
mkdir "$data/history-pending"
echo original >"$data/history-v5.sqlite"
echo segment >"$data/history-pending/123.json"
echo session >"$data/session-v5.json"
echo emergency >"$data/pending-session-v5.json"
for failure in deny truncate silent cancel; do
  echo '[]' >"$data/history.json"
  echo "$failure" >"$HOME/fail-copy"
  rm -f "$HOME/injected"
  respond
  expect_failure install --cleanup
  wait "$simulator"
  [[ -f "$HOME/injected" ]]
  rm -f "$HOME/fail-copy"
  live
  grep -q 'cập nhật' "$data/history.json"
  grep -q original "$data/history-v5.sqlite"
  grep -q segment "$data/history-pending/123.json"
  grep -q session "$data/session-v5.json"
  grep -q 'cập nhật' "$support"/NghiMatMac-backup.*/data/history.json
  pass "Không ghi đè dữ liệu đã chốt khi bước sao chép gặp lỗi ($failure)"
done
touch "$HOME/fail-bootout"
respond
expect_failure install
wait "$simulator"
live
grep -q kickstart "$HOME/starts"
pass 'Khởi động lại bản cũ nếu dừng dịch vụ lỗi sau khi chốt'
touch "$HOME/migration-failure"
respond
expect_failure install --cleanup
wait "$simulator"
live
grep -q original "$data/history-v5.sqlite"
grep -q session "$data/session-v5.json"
grep -q segment "$data/history-pending/123.json"
grep -q 'cập nhật' "$data/history.json"
[[ ! -e "$data/history-pending/new.json" && ! -e "$data/history-v5.sqlite-journal" ]]
pass 'Khôi phục nguyên thư mục, không ghép tệp SQLite hoặc phiên từ lần chuyển lỗi'
touch "$data/login-off" "$HOME/fail"
respond
expect_failure install --new
wait "$simulator"
live
[[ -f "$data/login-off" && ! -f "$data/start.once" ]]
grep -q session "$data/session-v5.json"
grep -q emergency "$data/pending-session-v5.json"
grep -q 'cập nhật' "$data/history.json"
pass 'Khởi động một lần sau khi cập nhật lỗi, giữ tùy chọn không tự chạy'
launchctl bootout
touch "$HOME/fail"
expect_failure install
[[ -f "$data/login-off" && ! -f "$HOME/job" && ! -f "$data/ready" ]]
pass 'Phục hồi khi đang tắt và không tự chạy'
rm "$data/login-off"
touch "$HOME/fail"
expect_failure install
[[ ! -e "$data/login-off" && ! -f "$HOME/job" && ! -f "$data/ready" ]]
pass 'Phục hồi khi đang tắt và vẫn tự chạy'
touch "$HOME/disabled"
"$script" install
live
[[ -f "$data/login-off" && ! -f "$HOME/disabled" ]]
pass 'Chuyển trạng thái launchctl disable cũ sang cờ không tự chạy'
launchctl bootout
touch "$HOME/job" "$HOME/waiting"
"$script" stop
[[ ! -f "$HOME/job" && -f "$data/login-off" && ! -f "$HOME/disabled" ]]
pass 'Dừng trong lúc tiến trình giám sát đang đợi'
touch "$HOME/job" "$HOME/waiting"
"$script" install
live
[[ -f "$data/login-off" && ! -f "$HOME/disabled" ]]
pass 'Cập nhật trong khi chờ chạy lại, tôn trọng lựa chọn đăng nhập'
touch "$HOME/slow"
echo '[]' >"$data/history.json"
respond
"$script" stop
wait "$simulator"
grep -q 'cập nhật' "$data/history.json"
[[ ! -e "$HOME/job" && -f "$data/login-off" ]]
rm -f "$HOME/slow"
"$script" start
live
[[ ! -e "$data/login-off" && ! -e "$HOME/disabled" ]]
pass 'Đợi phiên phản hồi chậm trước khi dừng, bật lại bằng start'
launchctl bootout
rm -f "$data/upgrade-session.json"
echo 600000 >"$data/pause.txt"
echo 1234567890000 >"$data/pause-until.txt"
rm "$data/manual-wait.json"
"$script" install
grep -q '1234567890000' "$data/pause-until.txt"
grep -q '600000' "$data/pause.txt"
grep -q original "$data/history-v5.sqlite"
grep -q segment "$data/history-pending/123.json"
grep -q session "$data/session-v5.json"
grep -q emergency "$data/pending-session-v5.json"
pass 'Giữ dữ liệu v5, hẹn giờ tạm dừng và các đoạn đang chờ lưu'
launchctl bootout
"$script" install --new --cleanup
[[ -f "$protected" && ! -e "$data/install-warning.txt" ]]
grep -q '"midpoint":20' "$data/durations.json"
grep -q '"closed":0' "$data/durations.json"
grep -q manual "$data/next-mode.txt"
grep -q 'cập nhật' "$data/history.json"
grep -q '2026-12-29' "$data/break-counts.json"
[[ ! -f "$data/pause-until.txt" && ! -f "$data/pause.txt" && ! -f "$data/session-v5.json" ]]
[[ ! -e "$data/pending-session-v5.json" ]]
pass 'Đặt lịch mới xóa hẹn giờ, giữ chế độ thủ công và hai lịch sử'
launchctl bootout
touch "$HOME/job" "$HOME/waiting"
"$script" uninstall
[[ -f "$data/history.json" && -f "$data/break-counts.json" && ! -d "$data/NghiMat.app" && ! -f "$HOME/job" ]]
pass 'Gỡ trong lúc giám sát đang đợi, giữ lịch sử'

